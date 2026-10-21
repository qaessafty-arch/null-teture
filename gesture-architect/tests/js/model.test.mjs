// Run with:  node --test tests/js/
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { History } from '../../frontend/src/history.js';
import { ArchitecturalModel, ModelError, validateDocument } from '../../frontend/src/model.js';

const close = (a, b, tol = 1e-9) => assert.ok(Math.abs(a - b) <= tol, `${a} != ${b}`);
const P = (x, y) => ({ x, y });

function room(m, w = 4, h = 3) {
  const pts = [P(0, 0), P(w, 0), P(w, h), P(0, h)];
  for (let i = 0; i < 4; i++) assert.ok(m.addWall({ start: pts[i], end: pts[(i + 1) % 4] }).ok);
}

test('a 4 m wall is exactly 4 m with default height and thickness', () => {
  const m = new ArchitecturalModel();
  const r = m.addWall({ start: P(0, 0), end: P(4, 0) });
  assert.ok(r.ok);
  const json = m.toJSON().walls[0];
  assert.equal(json.length, 4);
  assert.equal(json.height, 3);
  assert.equal(json.thickness, 0.2);
});

test('connected endpoints are recorded both ways', () => {
  const m = new ArchitecturalModel();
  const a = m.addWall({ start: P(0, 0), end: P(4, 0) }).id;
  const b = m.addWall({ start: P(4, 0), end: P(4, 3) }).id;
  assert.deepEqual(m.connectedWallIds(a), [b]);
  assert.deepEqual(m.connectedWallIds(b), [a]);
});

test('closing four walls creates a 12 m² room; a T-junction splits it in two', () => {
  const m = new ArchitecturalModel();
  room(m);
  assert.equal(m.rooms.length, 1);
  close(m.rooms[0].area, 12);
  assert.ok(m.addWall({ start: P(2, 0), end: P(2, 3) }).ok);
  assert.equal(m.walls.size, 7);
  assert.deepEqual(m.rooms.map((r) => r.area).sort(), [6, 6]);
  close(m.totalFloorArea(), 12);
});

test('invalid geometry is refused with a clear message and the model is unchanged', () => {
  const m = new ArchitecturalModel();
  room(m);
  const before = m.snapshot();
  assert.match(m.addWall({ start: P(2, -1), end: P(2, 4) }).error, /cross/);
  assert.match(m.addWall({ start: P(1, 0), end: P(3, 0) }).error, /overlap/);
  assert.match(m.addWall({ start: P(5, 5), end: P(5.01, 5) }).error, /too short/);
  assert.equal(m.snapshot(), before);
});

test('editing length keeps the start fixed and drags connected corners', () => {
  const m = new ArchitecturalModel();
  room(m);
  const top = m.wallList().find((w) => w.start.y === 0 && w.end.y === 0);
  assert.ok(m.updateWall(top.id, { length: 5 }).ok);
  close(m.getWall(top.id).end.x, 5);
  const right = m.wallList().find((w) => w.start.x === 5 && w.start.y === 0);
  assert.ok(right, 'the right wall followed the moved corner');
  close(m.rooms[0].area, 5 * 3 - 0.5 * 1 * 3, 1e-9);   // corner moved → trapezoid: (4 + 5) / 2 × 3
});

test('height, thickness and material changes are validated', () => {
  const m = new ArchitecturalModel();
  const id = m.addWall({ start: P(0, 0), end: P(4, 0) }).id;
  assert.ok(m.updateWall(id, { height: 2.7, thickness: 0.3, material: 'brick' }).ok);
  assert.deepEqual([m.getWall(id).height, m.getWall(id).thickness, m.getWall(id).material], [2.7, 0.3, 'brick']);
  assert.equal(m.updateWall(id, { height: -1 }).ok, false);
  assert.equal(m.updateWall(id, { material: 'cheese' }).ok, false);
});

test('doors and windows: placement, constraint checks and wall deletion', () => {
  const m = new ArchitecturalModel();
  const id = m.addWall({ start: P(0, 0), end: P(4, 0) }).id;
  const door = m.addOpening({ type: 'door', wallId: id, offset: 1 });
  assert.ok(door.ok);
  const json = m.toJSON().openings[0];
  assert.deepEqual(json.position, { x: 1, y: 0 });
  assert.equal(json.width, 0.9);
  assert.equal(m.addOpening({ type: 'window', wallId: id, offset: 1.5 }).ok, false);   // overlaps door
  assert.ok(m.addOpening({ type: 'window', wallId: id, offset: 3 }).ok);
  assert.equal(m.updateWall(id, { length: 2 }).ok, false);   // window would fall off the wall
  assert.ok(m.removeWall(id).ok);
  assert.equal(m.openings.size, 0);
});

test('move, rotate (including 180°) and scale keep exact geometry', () => {
  const m = new ArchitecturalModel();
  const id = m.addWall({ start: P(0, 0), end: P(4, 0) }).id;
  assert.ok(m.moveWall(id, 1, 2).ok);
  assert.deepEqual([m.getWall(id).start, m.getWall(id).end], [P(1, 2), P(5, 2)]);
  assert.ok(m.rotateWall(id, 90).ok);
  assert.deepEqual([m.getWall(id).start, m.getWall(id).end], [P(3, 0), P(3, 4)]);
  assert.ok(m.rotateWall(id, 180).ok);
  assert.deepEqual([m.getWall(id).start, m.getWall(id).end], [P(3, 4), P(3, 0)]);
  assert.ok(m.scaleWall(id, 1.5).ok);
  close(m.toJSON().walls[0].length, 6);
});

test('serialisation round trip preserves geometry, openings and room names', () => {
  const m = new ArchitecturalModel();
  room(m, 5, 4);
  const wid = m.wallList()[0].id;
  m.addOpening({ type: 'door', wallId: wid, offset: 2.5, hinge: 'right', swing: 'out' });
  m.renameRoom(m.rooms[0].id, 'Studio');
  const doc = JSON.parse(JSON.stringify(m.toJSON()));
  assert.equal(doc.units, 'm');
  const m2 = new ArchitecturalModel();
  m2.loadJSON(doc);
  assert.deepEqual(m2.toJSON().walls, doc.walls);
  assert.deepEqual(m2.toJSON().openings, doc.openings);
  assert.equal(m2.rooms[0].name, 'Studio');
  close(m2.rooms[0].area, 20);
  // new ids never collide with loaded ones
  const added = m2.addWall({ start: P(10, 10), end: P(12, 10) });
  assert.ok(!doc.walls.some((w) => w.id === added.id));
});

test('loading rejects broken files with readable errors', () => {
  assert.ok(validateDocument({}).length > 0);
  const bad = { format: 'gesture-architect', walls: [{ id: 'w1', start: { x: 0, y: 0 }, end: { x: 'a', y: 0 }, height: 3, thickness: 0.2 }], openings: [{ id: 'd1', type: 'door', wallId: 'nope', offset: 1, width: 0.9, height: 2.1, sill: 0 }] };
  const errors = validateDocument(bad);
  assert.ok(errors.some((e) => /start\/end/.test(e)));
  assert.ok(errors.some((e) => /does not exist/.test(e)));
  const m = new ArchitecturalModel();
  assert.throws(() => m.loadJSON(bad), ModelError);
  const crossing = { format: 'gesture-architect', walls: [
    { id: 'w1', start: { x: 0, y: 0 }, end: { x: 4, y: 0 }, height: 3, thickness: 0.2 },
    { id: 'w2', start: { x: 2, y: -1 }, end: { x: 2, y: 1 }, height: 3, thickness: 0.2 }] };
  assert.throws(() => m.loadJSON(crossing), /cross/);
});

test('undo / redo restore exact snapshots', () => {
  const m = new ArchitecturalModel();
  const h = new History(m);
  h.record('wall', () => m.addWall({ start: P(0, 0), end: P(4, 0) }));
  const id = m.wallList()[0].id;
  h.record('height', () => m.updateWall(id, { height: 2.4 }));
  h.undo();
  assert.equal(m.getWall(id).height, 3);
  h.undo();
  assert.equal(m.walls.size, 0);
  h.redo(); h.redo();
  assert.equal(m.getWall(id).height, 2.4);
  // a failed operation adds no history step
  const steps = h.undoStack.length;
  h.record('bad', () => m.updateWall(id, { height: -5 }));
  assert.equal(h.undoStack.length, steps);
});

test('ROOM tool: one rectangle makes four connected walls; neighbours share walls', () => {
  const m = new ArchitecturalModel();
  const r1 = m.addRoom(P(0, 0), P(4, 3));
  assert.ok(r1.ok);
  assert.equal(m.walls.size, 4);
  close(m.rooms[0].area, 12);
  const r2 = m.addRoom(P(4, 0), P(7, 3));          // shares the x = 4 wall
  assert.ok(r2.ok, r2.error);
  assert.equal(m.walls.size, 7);
  assert.deepEqual(m.rooms.map((r) => r.area).sort((a, b) => a - b), [9, 12]);
  const r3 = m.addRoom(P(0, 3), P(7, 6));          // shares two partial edges, splits nothing wrongly
  assert.ok(r3.ok, r3.error);
  close(m.totalFloorArea(), 12 + 9 + 21);
  assert.equal(m.addRoom(P(10, 10), P(10.2, 12)).ok, false);   // too narrow
});

test('deleting a room keeps the walls shared with its neighbour', () => {
  const m = new ArchitecturalModel();
  m.addRoom(P(0, 0), P(4, 3));
  m.addRoom(P(4, 0), P(7, 3));
  const small = m.rooms.find((r) => Math.abs(r.area - 9) < 1e-9);
  assert.ok(m.removeRoom(small.id).ok);
  assert.equal(m.rooms.length, 1);
  close(m.rooms[0].area, 12);
});

test('split and duplicate walls', () => {
  const m = new ArchitecturalModel();
  const id = m.addWall({ start: P(0, 0), end: P(4, 0) }).id;
  assert.ok(m.splitWall(id).ok);
  assert.equal(m.walls.size, 2);
  assert.deepEqual(m.getWall(id).end, P(2, 0));
  const dup = m.duplicate({ kind: 'wall', id });
  assert.ok(dup.ok);
  close(m.toJSON().walls.find((w) => w.id === dup.id).length, 2);
});

test('furniture: add, move, rotate, validate, serialise', () => {
  const m = new ArchitecturalModel();
  const bed = m.addFurniture({ type: 'bed', x: 2, y: 3 });
  assert.ok(bed.ok);
  const f = m.getFurniture(bed.id);
  assert.deepEqual([f.w, f.d, f.h], [1.6, 2.0, 0.5]);              // real catalogue size
  assert.ok(m.moveFurniture(bed.id, 0.5, -1).ok);
  assert.ok(m.rotateFurniture(bed.id, 450).ok);
  assert.deepEqual([m.getFurniture(bed.id).x, m.getFurniture(bed.id).y, m.getFurniture(bed.id).rotation], [2.5, 2, 90]);
  assert.equal(m.addFurniture({ type: 'spaceship', x: 0, y: 0 }).ok, false);
  assert.equal(m.updateFurniture(bed.id, { w: -1 }).ok, false);
  const copy = m.duplicate({ kind: 'furniture', id: bed.id });
  assert.ok(copy.ok);
  const doc = JSON.parse(JSON.stringify(m.toJSON()));
  assert.equal(doc.furniture.length, 2);
  const m2 = new ArchitecturalModel();
  m2.loadJSON(doc);
  assert.deepEqual(m2.toJSON().furniture, doc.furniture);
});

test('locked walls cannot be moved, edited or deleted; neighbours cannot drag them', () => {
  const m = new ArchitecturalModel();
  room(m);
  const top = m.wallList().find((w) => w.start.y === 0 && w.end.y === 0);
  const side = m.wallList().find((w) => w.start.x === 4 && w.end.x === 4);
  assert.ok(m.setLocked({ kind: 'wall', id: top.id }, true).ok);
  assert.ok(m.isLocked({ kind: 'wall', id: top.id }));
  for (const r of [m.moveWall(top.id, 0, 1), m.updateWall(top.id, { height: 4 }), m.removeWall(top.id), m.moveWall(side.id, 1, 0)]) {
    assert.equal(r.ok, false);
    assert.match(r.error, /locked/);
  }
  close(m.walls.get(top.id).end.x, 4);
  // an interior wall may end on the locked wall (it is split, but does not move)
  assert.ok(m.addWall({ start: P(2, 0), end: P(2, 3) }).ok);
  assert.equal(m.wallList().filter((w) => w.locked).length, 2);
  assert.ok(m.setLocked({ kind: 'wall', id: top.id }, false).ok);
  assert.equal(m.moveWall(side.id, 1, 0).ok, false);      // the other half of the split wall is still locked
  assert.ok(m.setAllLocked(false).ok);
  assert.ok(m.moveWall(side.id, 1, 0).ok);
});

test('lock a room, furniture and openings; locks survive save/load and undo', () => {
  const m = new ArchitecturalModel();
  const h = new History(m);
  room(m);
  const wall = m.wallList()[0];
  const door = m.addOpening({ type: 'door', wallId: wall.id, offset: 2 }).id;
  const bed = m.addFurniture({ type: 'bed', x: 2, y: 1.5 }).id;
  assert.ok(m.setLocked({ kind: 'room', id: m.rooms[0].id }, true).ok);
  assert.ok(m.isLocked({ kind: 'room', id: m.rooms[0].id }));
  assert.equal(m.removeRoom(m.rooms[0].id).ok, false);
  assert.equal(m.updateOpening(door, { offset: 1 }).ok, false);
  assert.ok(m.moveFurniture(bed, 0.5, 0).ok);
  assert.ok(m.setLocked({ kind: 'furniture', id: bed }, true).ok);
  assert.equal(m.moveFurniture(bed, 0.5, 0).ok, false);
  assert.equal(m.removeFurniture(bed).ok, false);

  const json = JSON.parse(JSON.stringify(m.toJSON()));
  assert.ok(json.walls.every((w) => w.locked === true));
  assert.equal(json.openings[0].locked, true);
  assert.equal(json.furniture[0].locked, true);
  const m2 = new ArchitecturalModel();
  m2.loadJSON(json);
  assert.ok(m2.isLocked({ kind: 'furniture', id: bed }));
  assert.equal(m2.moveWall(wall.id, 1, 0).ok, false);

  assert.ok(h.record('unlock', () => m.setAllLocked(false)).ok);
  assert.equal(m.hasLocks(), false);
  h.undo();                                                  // undo the unlock: locked again
  assert.ok(m.isLocked({ kind: 'furniture', id: bed }));
  assert.ok(m.setAllLocked(false).ok);
  assert.ok(m.setAllLocked(true).ok);
  assert.ok(m.isLocked({ kind: 'wall', id: wall.id }));
  assert.equal(m.isLocked({ kind: 'furniture', id: bed }), false);
});
