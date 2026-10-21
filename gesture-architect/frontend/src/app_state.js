// Small shared UI state (tool, selection, snapping options). Views subscribe to it.

export const TOOLS = ['select', 'wall', 'room', 'door', 'window', 'furniture', 'rotate'];

export class AppState extends EventTarget {
  constructor() {
    super();
    this.tool = 'select';
    this.selection = null;      // { kind: 'wall' | 'opening' | 'room', id }
    this.gridSize = 0.1;        // metres
    this.snapGrid = true;
    this.ortho = true;          // right-angle constraint while drawing
    this.snapAngles = true;     // rotate in 15° steps
    this.showDimensions = true;
    this.axisLock = true;       // drags move along x OR y only (steadier with a hand)
    this.cursor = null;         // world point under the pointer (metres)
    this.live = null;           // live drawing measurement
    this.furnitureType = 'bed'; // what the FURNITURE tool places
  }

  _emit(type) {
    this.dispatchEvent(new Event(type));
  }

  setTool(tool) {
    if (!TOOLS.includes(tool) || tool === this.tool) return;
    this.tool = tool;
    this._emit('tool');
  }

  nextTool() {
    this.setTool(TOOLS[(TOOLS.indexOf(this.tool) + 1) % TOOLS.length]);
  }

  select(selection) {
    const same = (a, b) => (!a && !b) || (a && b && a.kind === b.kind && a.id === b.id);
    if (same(selection, this.selection)) return;
    this.selection = selection;
    this._emit('selection');
  }

  setOption(key, value) {
    this[key] = value;
    this._emit('options');
  }

  setCursor(point, live) {
    this.cursor = point;
    this.live = live;
    this._emit('cursor');
  }
}
