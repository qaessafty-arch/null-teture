// Run with:  node --test tests/js/
import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  detectRooms, distance, nearestEndpoint, pointInRect, polygonArea, rectCorners, roundTo, segmentRelation, snapAngle,
  uncoveredParts,
  snapToGrid, validateOpening, wallLength, wallPieces,
} from '../../frontend/src/geometry.js';
import { PlanViewport, formatLength, parseLength } from '../../frontend/src/measurement_system.js';

const TOL = 1e-9;
const close = (a, b, tol = TOL) => assert.ok(Math.abs(a - b) <= tol, `${a} != ${b}`);
const W = (id, a, b, extra = {}) => ({ id, start: { x: a[0], y: a[1] }, end: { x: b[0], y: b[1] }, thickness: 0.2, height: 3, ...extra });

test('pixel ↔ metre conversion uses the drawing scale and zoom', () => {
  const v = new PlanViewport({ pxPerMetre: 100 });
  close(v.pxToMetres(100), 1);
  close(v.metresToPx(4), 400);
  v.zoom = 2;
  close(v.pxToMetres(100), 0.5);
  v.panX = 37; v.panY = -12;
  const world = { x: 4.25, y: -1.5 };
  const back = v.screenToWorld(v.worldToScreen(world));
  close(back.x, world.x, 1e-12); close(back.y, world.y, 1e-12);
});

test('zooming keeps the point under the cursor and never changes model units', () => {
  const v = new PlanViewport({ pxPerMetre: 100 });
  const screen = { x: 300, y: 200 };
  const before = v.screenToWorld(screen);
  v.zoomAt(screen, 3.7);
  const after = v.screenToWorld(screen);
  close(before.x, after.x, 1e-9); close(before.y, after.y, 1e-9);
  close(v.pxToMetres(v.metresToPx(4)), 4);
});

test('typed lengths are parsed in metres', () => {
  assert.equal(parseLength('4'), 4);
  assert.equal(parseLength('4.25'), 4.25);
  assert.equal(parseLength('4,25 m'), 4.25);
  assert.equal(parseLength('420cm'), 4.2);
  assert.equal(parseLength('4200 mm'), 4.2);
  assert.ok(Number.isNaN(parseLength('four')));
  assert.equal(formatLength(4), '4.00 m');
});

test('wall length is the centre-line distance', () => {
  close(wallLength(W('a', [0, 0], [3, 4])), 5);
  close(wallLength(W('a', [1.5, -2], [1.5, 2])), 4);
});

test('grid snapping does not accumulate floating-point noise', () => {
  assert.deepEqual(snapToGrid({ x: 0.31, y: 2.68 }, 0.1), { x: 0.3, y: 2.7 });
  assert.deepEqual(snapToGrid({ x: 4.06, y: -0.04 }, 0.25), { x: 4, y: 0 });
  assert.equal(roundTo(2.7), 2.7);
  assert.equal(roundTo(0.1 + 0.2), 0.3);
});

test('corner snapping: right angles and exact lengths', () => {
  const p = snapAngle({ x: 0, y: 0 }, { x: 3.9, y: 0.4 }, 90, 0.1);
  assert.deepEqual(p, { x: 3.9, y: 0 });
  const q = snapAngle({ x: 1, y: 1 }, { x: 1.2, y: 4.04 }, 90, 0.1);
  assert.deepEqual(q, { x: 1, y: 4 });
});

test('nearest endpoint finds connected corners within tolerance', () => {
  const walls = [W('a', [0, 0], [4, 0]), W('b', [4, 0], [4, 3])];
  const hit = nearestEndpoint({ x: 4.03, y: 0.02 }, walls, 0.05);
  assert.deepEqual(hit.point, { x: 4, y: 0 });
  assert.equal(nearestEndpoint({ x: 2, y: 2 }, walls, 0.05), null);
});

test('segment relations classify junctions, crossings and overlaps', () => {
  const r = (a, b, c, d) => segmentRelation({ x: a[0], y: a[1] }, { x: b[0], y: b[1] }, { x: c[0], y: c[1] }, { x: d[0], y: d[1] }).type;
  assert.equal(r([0, 0], [4, 0], [2, -1], [2, 1]), 'cross');
  assert.equal(r([0, 0], [4, 0], [4, 0], [4, 3]), 'joint');
  assert.equal(r([0, 0], [4, 0], [2, 0], [2, 3]), 'touch');
  assert.equal(r([0, 0], [4, 0], [2, 0], [6, 0]), 'overlap');
  assert.equal(r([0, 0], [4, 0], [4, 0], [6, 0]), 'joint');
  assert.equal(r([0, 0], [4, 0], [0, 1], [4, 1]), 'none');
});

test('room detection and area', () => {
  const sq = [W('a', [0, 0], [4, 0]), W('b', [4, 0], [4, 3]), W('c', [4, 3], [0, 3]), W('d', [0, 3], [0, 0])];
  const rooms = detectRooms(sq);
  assert.equal(rooms.length, 1);
  close(rooms[0].area, 12);
  close(rooms[0].perimeter, 14);
  // wall direction does not matter
  const reversed = sq.map((w) => ({ ...w, start: w.end, end: w.start }));
  close(detectRooms(reversed)[0].area, 12);
  // an open chain encloses nothing
  assert.equal(detectRooms(sq.slice(0, 3)).length, 0);
  // L-shaped room: 6×4 minus 3×2 = 18 m²
  const L = [[0, 0], [6, 0], [6, 2], [3, 2], [3, 4], [0, 4]];
  const lw = L.map((p, i) => W(`l${i}`, p, L[(i + 1) % L.length]));
  close(detectRooms(lw)[0].area, 18);
  close(polygonArea(L.map(([x, y]) => ({ x, y }))), 18);
});

test('2D → 3D: a wall with a door becomes three solid pieces with exact dimensions', () => {
  const pieces = wallPieces(4, 3, [{ offset: 2, width: 0.9, sill: 0, height: 2.1 }]);
  assert.equal(pieces.length, 3);
  const volume = pieces.reduce((s, p) => s + (p.s1 - p.s0) * (p.z1 - p.z0), 0);
  close(volume, 4 * 3 - 0.9 * 2.1, 1e-12);            // face area minus the door hole
  const lintel = pieces.find((p) => p.z0 > 0);
  close(lintel.z0, 2.1); close(lintel.z1, 3); close(lintel.s1 - lintel.s0, 0.9);
});

test('2D → 3D: windows leave a sill piece and a lintel piece; corners extend the ends', () => {
  const pieces = wallPieces(5, 3, [{ offset: 2.5, width: 1.2, sill: 0.9, height: 1.2 }], 0.1, 0.1);
  assert.equal(pieces.length, 4);
  close(pieces[0].s0, -0.1);
  close(pieces[pieces.length - 1].s1, 5.1);
  const total = pieces.reduce((s, p) => s + (p.s1 - p.s0) * (p.z1 - p.z0), 0);
  close(total, 5.2 * 3 - 1.2 * 1.2, 1e-12);
});

test('door and window placement constraints', () => {
  const wall = W('a', [0, 0], [4, 0]);
  const door = { id: 'd1', offset: 2, width: 0.9, sill: 0, height: 2.1 };
  assert.equal(validateOpening(wall, door), null);
  assert.match(validateOpening(wall, { ...door, offset: 0.3 }), /does not fit/);
  assert.match(validateOpening(wall, { ...door, height: 3.2 }), /above the wall height/);
  assert.match(validateOpening(wall, { ...door, id: 'd2', offset: 2.5 }, [door]), /overlaps/);
  assert.equal(validateOpening(wall, { ...door, id: 'd2', offset: 3.3 }, [door]), null);
  assert.ok(distance(wall.start, wall.end) === 4);
});

test('uncovered parts of an edge skip stretches already covered by walls', () => {
  const walls = [W('a', [1, 0], [2, 0]), W('b', [3, 0], [5, 0]), W('c', [0, 1], [5, 1])];
  const parts = uncoveredParts({ x: 0, y: 0 }, { x: 4, y: 0 }, walls);
  assert.deepEqual(parts, [{ start: { x: 0, y: 0 }, end: { x: 1, y: 0 } }, { start: { x: 2, y: 0 }, end: { x: 3, y: 0 } }]);
  assert.deepEqual(uncoveredParts({ x: 1, y: 0 }, { x: 2, y: 0 }, walls), []);
});

test('rotated rectangles for furniture hit-testing', () => {
  assert.ok(pointInRect({ x: 0.7, y: 0 }, 0, 0, 1.6, 0.4, 0));
  assert.ok(!pointInRect({ x: 0.7, y: 0 }, 0, 0, 1.6, 0.4, 90));
  assert.ok(pointInRect({ x: 0, y: 0.7 }, 0, 0, 1.6, 0.4, 90));
  const c = rectCorners(0, 0, 2, 1, 90);
  close(Math.max(...c.map((p) => p.y)), 1);
});
