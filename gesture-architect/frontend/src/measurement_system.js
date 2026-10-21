// Screen ↔ world conversion for the 2D plan. The model is always in metres;
// zooming or panning only changes this view transform, never the geometry.

export class PlanViewport {
  constructor({ pxPerMetre = 100 } = {}) {
    this.pxPerMetre = pxPerMetre;   // drawing scale at 100 % zoom
    this.zoom = 1;
    this.panX = 0;                  // screen position of world origin (px)
    this.panY = 0;
  }

  get scale() {
    return this.pxPerMetre * this.zoom;   // screen px per metre right now
  }

  setPxPerMetre(value) {
    if (Number.isFinite(value) && value >= 10 && value <= 1000) this.pxPerMetre = value;
  }

  worldToScreen(p) {
    return { x: this.panX + p.x * this.scale, y: this.panY + p.y * this.scale };
  }

  screenToWorld(p) {
    return { x: (p.x - this.panX) / this.scale, y: (p.y - this.panY) / this.scale };
  }

  pxToMetres(px) {
    return px / this.scale;
  }

  metresToPx(m) {
    return m * this.scale;
  }

  /** Zoom around a screen point so the world point under it stays put. */
  zoomAt(screen, factor) {
    const before = this.screenToWorld(screen);
    this.zoom = Math.min(20, Math.max(0.05, this.zoom * factor));
    this.panX = screen.x - before.x * this.scale;
    this.panY = screen.y - before.y * this.scale;
  }

  /** Fit world bounds (metres) into a w×h screen area with a margin. */
  fit(bounds, w, h, marginPx = 60) {
    if (!bounds) bounds = { minX: -1, minY: -1, maxX: 9, maxY: 7 };   // empty plan: show a 10 × 8 m area
    const bw = Math.max(1, bounds.maxX - bounds.minX), bh = Math.max(1, bounds.maxY - bounds.minY);
    const s = Math.min((w - 2 * marginPx) / bw, (h - 2 * marginPx) / bh);
    this.zoom = Math.min(20, Math.max(0.05, s / this.pxPerMetre));
    this.panX = w / 2 - ((bounds.minX + bounds.maxX) / 2) * this.scale;
    this.panY = h / 2 - ((bounds.minY + bounds.maxY) / 2) * this.scale;
  }
}

export const formatLength = (m, decimals = 2) => `${(Number.isFinite(m) ? m : 0).toFixed(decimals)} m`;
export const formatArea = (m2) => `${(Number.isFinite(m2) ? m2 : 0).toFixed(2)} m²`;
export const formatAngle = (deg) => `${(((deg % 360) + 360) % 360).toFixed(1)}°`;

/**
 * Parse a user-typed length into metres. Accepts "4", "4.25", "4,25", "4.2m",
 * "420cm", "4200mm", "4200 mm". Returns NaN if it cannot be read.
 */
export function parseLength(text) {
  if (typeof text !== 'string') return Number.isFinite(text) ? text : NaN;
  const m = text.trim().toLowerCase().replace(',', '.').match(/^(-?\d+(?:\.\d+)?|-?\.\d+)\s*(mm|cm|m)?$/);
  if (!m) return NaN;
  const value = parseFloat(m[1]);
  const unit = m[2] || 'm';
  return unit === 'mm' ? value / 1000 : unit === 'cm' ? value / 100 : value;
}

/** Pick a "nice" scale-bar length (1, 2, 5 × 10^n metres) close to the target pixel width. */
export function niceScaleBar(scale, targetPx = 120) {
  const raw = targetPx / scale;
  const pow = 10 ** Math.floor(Math.log10(raw));
  const nice = [1, 2, 5, 10].map((f) => f * pow).find((v) => v >= raw * 0.75) || 10 * pow;
  return { metres: nice, px: nice * scale };
}
