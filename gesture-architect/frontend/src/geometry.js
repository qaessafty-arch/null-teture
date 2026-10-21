// Pure 2D architectural geometry. Every coordinate is in metres.
// Plan coordinates: x to the right, y downwards (same as the screen).
// No DOM or Three.js here, so everything can be unit-tested with Node.

export const EPS = 1e-6;
export const JOIN_TOL = 1e-4;          // endpoints closer than this are the same corner
export const MIN_WALL_LENGTH = 0.05;   // m
export const OPENING_MARGIN = 0.05;    // m kept between an opening and a wall end / other opening

/** Round to a step and strip binary noise, so 2.7 stays 2.7 (not 2.6999999999999997). */
export function roundTo(v, step = 1e-6) {
  const decimals = Math.max(0, Math.ceil(-Math.log10(step) - 1e-9));
  return Number((Math.round(v / step) * step).toFixed(decimals)) + 0;
}
export const distance = (a, b) => Math.hypot(b.x - a.x, b.y - a.y);
export const wallLength = (w) => distance(w.start, w.end);
export const samePoint = (a, b, tol = JOIN_TOL) => distance(a, b) <= tol;
export const lerp = (a, b, t) => ({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t });

export function wallDirection(w) {
  const len = wallLength(w);
  if (len < EPS) return { x: 1, y: 0 };
  return { x: (w.end.x - w.start.x) / len, y: (w.end.y - w.start.y) / len };
}

/** Angle of a wall in degrees, 0 = pointing right, 90 = pointing down. */
export function wallAngle(w) {
  return (Math.atan2(w.end.y - w.start.y, w.end.x - w.start.x) * 180) / Math.PI;
}

export function snapToGrid(p, grid) {
  if (!grid || grid <= 0) return { x: p.x, y: p.y };
  return { x: roundTo(Math.round(p.x / grid) * grid), y: roundTo(Math.round(p.y / grid) * grid) };
}

/** Rotate ``p`` around ``anchor`` to the nearest multiple of ``stepDeg``; optionally snap the length. */
export function snapAngle(anchor, p, stepDeg = 90, lengthStep = 0) {
  let len = distance(anchor, p);
  if (len < EPS) return { x: anchor.x, y: anchor.y };
  if (lengthStep > 0) len = Math.max(lengthStep, Math.round(len / lengthStep) * lengthStep);
  const step = (stepDeg * Math.PI) / 180;
  const angle = Math.round(Math.atan2(p.y - anchor.y, p.x - anchor.x) / step) * step;
  return { x: roundTo(anchor.x + Math.cos(angle) * len), y: roundTo(anchor.y + Math.sin(angle) * len) };
}

/** Point at an exact distance from ``anchor`` in the direction of ``toward``. */
export function pointAtDistance(anchor, toward, length) {
  const d = distance(anchor, toward);
  const dir = d < EPS ? { x: 1, y: 0 } : { x: (toward.x - anchor.x) / d, y: (toward.y - anchor.y) / d };
  return { x: roundTo(anchor.x + dir.x * length), y: roundTo(anchor.y + dir.y * length) };
}

export function projectOnSegment(p, a, b) {
  const dx = b.x - a.x, dy = b.y - a.y;
  const len2 = dx * dx + dy * dy;
  const t = len2 < EPS ? 0 : Math.max(0, Math.min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2));
  const point = { x: a.x + dx * t, y: a.y + dy * t };
  return { t, point, dist: distance(p, point) };
}

export function nearestEndpoint(p, walls, tol) {
  let best = null;
  for (const w of walls) {
    for (const end of ['start', 'end']) {
      const d = distance(p, w[end]);
      if (d <= tol && (!best || d < best.dist)) best = { point: { ...w[end] }, wallId: w.id, end, dist: d };
    }
  }
  return best;
}

export function nearestWall(p, walls, tol) {
  let best = null;
  for (const w of walls) {
    const pr = projectOnSegment(p, w.start, w.end);
    const reach = tol + (w.thickness || 0) / 2;
    if (pr.dist <= reach && (!best || pr.dist < best.dist)) best = { wall: w, ...pr };
  }
  return best;
}

const cross = (ax, ay, bx, by) => ax * by - ay * bx;

/**
 * Relationship of segments ab and cd:
 *  'none'    - no contact
 *  'joint'   - they share an endpoint only
 *  'touch'   - an endpoint of one lies on the interior of the other (T-junction)
 *  'cross'   - they cross at interior points
 *  'overlap' - collinear with a shared stretch of positive length
 */
export function segmentRelation(a, b, c, d, tol = JOIN_TOL) {
  const r = { x: b.x - a.x, y: b.y - a.y };
  const s = { x: d.x - c.x, y: d.y - c.y };
  const denom = cross(r.x, r.y, s.x, s.y);
  const qp = { x: c.x - a.x, y: c.y - a.y };
  const lenR = Math.hypot(r.x, r.y), lenS = Math.hypot(s.x, s.y);
  if (lenR < EPS || lenS < EPS) return { type: 'none' };

  if (Math.abs(denom) / (lenR * lenS) < 1e-9) {
    // Parallel. Collinear if c lies on the infinite line through ab.
    if (Math.abs(cross(qp.x, qp.y, r.x, r.y)) / lenR > tol) return { type: 'none' };
    const t0 = (qp.x * r.x + qp.y * r.y) / (lenR * lenR);
    const t1 = t0 + (s.x * r.x + s.y * r.y) / (lenR * lenR);
    const lo = Math.max(0, Math.min(t0, t1)), hi = Math.min(1, Math.max(t0, t1));
    if ((hi - lo) * lenR > tol) return { type: 'overlap' };
    if (hi - lo >= -tol / lenR) return { type: 'joint', point: lerp(a, b, (lo + hi) / 2) };
    return { type: 'none' };
  }
  const t = cross(qp.x, qp.y, s.x, s.y) / denom;
  const u = cross(qp.x, qp.y, r.x, r.y) / denom;
  const tTol = tol / lenR, uTol = tol / lenS;
  if (t < -tTol || t > 1 + tTol || u < -uTol || u > 1 + uTol) return { type: 'none' };
  const point = lerp(a, b, t);
  const tEnd = t <= tTol || t >= 1 - tTol;
  const uEnd = u <= uTol || u >= 1 - uTol;
  if (tEnd && uEnd) return { type: 'joint', point };
  if (tEnd || uEnd) return { type: 'touch', point };
  return { type: 'cross', point };
}

/** Signed area by the shoelace formula (sign depends on vertex order). */
export function signedArea(points) {
  let sum = 0;
  for (let i = 0; i < points.length; i++) {
    const p = points[i], q = points[(i + 1) % points.length];
    sum += p.x * q.y - q.x * p.y;
  }
  return sum / 2;
}

export const polygonArea = (points) => Math.abs(signedArea(points));

export function polygonPerimeter(points) {
  let sum = 0;
  for (let i = 0; i < points.length; i++) sum += distance(points[i], points[(i + 1) % points.length]);
  return sum;
}

export function polygonCentroid(points) {
  const a = signedArea(points);
  if (Math.abs(a) < EPS) {
    const n = points.length || 1;
    return { x: points.reduce((s, p) => s + p.x, 0) / n, y: points.reduce((s, p) => s + p.y, 0) / n };
  }
  let cx = 0, cy = 0;
  for (let i = 0; i < points.length; i++) {
    const p = points[i], q = points[(i + 1) % points.length];
    const f = p.x * q.y - q.x * p.y;
    cx += (p.x + q.x) * f;
    cy += (p.y + q.y) * f;
  }
  return { x: cx / (6 * a), y: cy / (6 * a) };
}

export function pointInPolygon(p, points) {
  let inside = false;
  for (let i = 0, j = points.length - 1; i < points.length; j = i++) {
    const a = points[i], b = points[j];
    if ((a.y > p.y) !== (b.y > p.y) && p.x < ((b.x - a.x) * (p.y - a.y)) / (b.y - a.y) + a.x) inside = !inside;
  }
  return inside;
}

const keyOf = (p) => `${roundTo(p.x, 1e-4).toFixed(4)},${roundTo(p.y, 1e-4).toFixed(4)}`;

/**
 * Rooms are the enclosed faces of the wall graph. Each directed edge is followed,
 * always turning to the next edge clockwise at every corner; this walks around every
 * face exactly once. Enclosed faces come out with positive signed area, the outside
 * of each wall cluster with negative area.
 */
export function detectRooms(walls, minArea = 0.01) {
  const nodes = new Map();      // key -> {point, out: [{to, angle, wallId}]}
  const node = (p) => {
    const k = keyOf(p);
    if (!nodes.has(k)) nodes.set(k, { key: k, point: { x: p.x, y: p.y }, out: [] });
    return nodes.get(k);
  };
  for (const w of walls) {
    if (wallLength(w) < EPS) continue;
    const a = node(w.start), b = node(w.end);
    if (a === b) continue;
    a.out.push({ to: b.key, angle: Math.atan2(b.point.y - a.point.y, b.point.x - a.point.x), wallId: w.id });
    b.out.push({ to: a.key, angle: Math.atan2(a.point.y - b.point.y, a.point.x - b.point.x), wallId: w.id });
  }
  for (const n of nodes.values()) n.out.sort((p, q) => p.angle - q.angle);

  const visited = new Set();
  const rooms = [];
  for (const start of nodes.values()) {
    for (const firstEdge of start.out) {
      const firstId = `${start.key}>${firstEdge.to}>${firstEdge.wallId}`;
      if (visited.has(firstId)) continue;
      const points = [], wallIds = [], keys = [];
      let from = start, edge = firstEdge, guard = 0;
      while (guard++ < 10000) {
        const id = `${from.key}>${edge.to}>${edge.wallId}`;
        if (visited.has(id)) break;
        visited.add(id);
        points.push(from.point);
        keys.push(from.key);
        wallIds.push(edge.wallId);
        const to = nodes.get(edge.to);
        const back = to.out.findIndex((e) => e.to === from.key && e.wallId === edge.wallId);
        const next = to.out[(back - 1 + to.out.length) % to.out.length];
        from = to;
        edge = next;
      }
      const area = signedArea(points);
      if (area > minArea) {
        rooms.push({
          key: [...new Set(keys)].sort().join('|'),
          points,
          area,
          perimeter: polygonPerimeter(points),
          wallIds: [...new Set(wallIds)],
        });
      }
    }
  }
  return rooms;
}

/**
 * Solid pieces of a wall after cutting its openings, in wall-local metres:
 * s along the wall (0 = start, may extend past both ends), z up from the floor.
 */
export function wallPieces(length, height, openings, extStart = 0, extEnd = 0) {
  const holes = openings
    .map((o) => ({
      a: o.offset - o.width / 2,
      b: o.offset + o.width / 2,
      z0: Math.max(0, o.sill),
      z1: Math.min(height, o.sill + o.height),
    }))
    .sort((p, q) => p.a - q.a);
  const pieces = [];
  let cursor = -extStart;
  for (const h of holes) {
    if (h.a > cursor + EPS) pieces.push({ s0: cursor, s1: h.a, z0: 0, z1: height });
    if (h.z0 > EPS) pieces.push({ s0: h.a, s1: h.b, z0: 0, z1: h.z0 });
    if (h.z1 < height - EPS) pieces.push({ s0: h.a, s1: h.b, z0: h.z1, z1: height });
    cursor = Math.max(cursor, h.b);
  }
  if (length + extEnd > cursor + EPS) pieces.push({ s0: cursor, s1: length + extEnd, z0: 0, z1: height });
  return pieces;
}

/** Returns an error message if the opening does not fit, otherwise null. */
export function validateOpening(wall, opening, others = []) {
  const len = wallLength(wall);
  const a = opening.offset - opening.width / 2;
  const b = opening.offset + opening.width / 2;
  if (!(opening.width >= 0.3)) return 'Opening width must be at least 0.30 m.';
  if (!(opening.height >= 0.3)) return 'Opening height must be at least 0.30 m.';
  if (opening.sill < 0) return 'Sill height cannot be negative.';
  if (opening.sill + opening.height > wall.height + EPS) {
    return `Opening top (${(opening.sill + opening.height).toFixed(2)} m) is above the wall height (${wall.height.toFixed(2)} m).`;
  }
  if (a < OPENING_MARGIN - EPS || b > len - OPENING_MARGIN + EPS) {
    return `Opening (${opening.width.toFixed(2)} m) does not fit on this wall (${len.toFixed(2)} m) at that position.`;
  }
  for (const o of others) {
    if (o.id === opening.id) continue;
    const oa = o.offset - o.width / 2, ob = o.offset + o.width / 2;
    if (a < ob + OPENING_MARGIN - EPS && oa < b + OPENING_MARGIN - EPS) return 'Opening overlaps another opening on this wall.';
  }
  return null;
}

/** Plan position of an opening's centre. */
export function openingPosition(wall, offset) {
  const d = wallDirection(wall);
  return { x: wall.start.x + d.x * offset, y: wall.start.y + d.y * offset };
}

export function boundsOf(points) {
  if (!points.length) return null;
  const xs = points.map((p) => p.x), ys = points.map((p) => p.y);
  return { minX: Math.min(...xs), minY: Math.min(...ys), maxX: Math.max(...xs), maxY: Math.max(...ys) };
}

/**
 * Parts of segment a→b NOT already covered by collinear walls, as [{start, end}].
 * Used by the ROOM tool so a new room shares an existing wall instead of overlapping it.
 */
export function uncoveredParts(a, b, walls, minLength = MIN_WALL_LENGTH) {
  const len = distance(a, b);
  if (len < EPS) return [];
  const covered = [];
  for (const w of walls) {
    if (segmentRelation(a, b, w.start, w.end).type !== 'overlap') continue;
    const t0 = projectOnSegment(w.start, a, b).t, t1 = projectOnSegment(w.end, a, b).t;
    covered.push([Math.min(t0, t1), Math.max(t0, t1)]);
  }
  covered.sort((p, q) => p[0] - q[0]);
  const parts = [];
  let cursor = 0;
  for (const [c0, c1] of covered) {
    if ((c0 - cursor) * len >= minLength) parts.push([cursor, c0]);
    cursor = Math.max(cursor, c1);
  }
  if ((1 - cursor) * len >= minLength) parts.push([cursor, 1]);
  const at = (t) => ({ x: roundTo(a.x + (b.x - a.x) * t), y: roundTo(a.y + (b.y - a.y) * t) });
  return parts.map(([t0, t1]) => ({ start: at(t0), end: at(t1) }));
}

/** Corners of a w×d rectangle centred on (x, y), rotated by deg (clockwise on screen). */
export function rectCorners(x, y, w, d, deg) {
  const a = (deg * Math.PI) / 180, c = Math.cos(a), s = Math.sin(a);
  return [[-w / 2, -d / 2], [w / 2, -d / 2], [w / 2, d / 2], [-w / 2, d / 2]]
    .map(([u, v]) => ({ x: x + u * c - v * s, y: y + u * s + v * c }));
}

export function pointInRect(p, x, y, w, d, deg) {
  const a = (-deg * Math.PI) / 180, c = Math.cos(a), s = Math.sin(a);
  const u = (p.x - x) * c - (p.y - y) * s, v = (p.x - x) * s + (p.y - y) * c;
  return Math.abs(u) <= w / 2 && Math.abs(v) <= d / 2;
}
