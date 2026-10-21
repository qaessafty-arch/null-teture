// Converts the 2D model into Three.js geometry. World units are metres:
// plan (x, y) → 3D (X = x, Z = y), Y is up, the floor is at Y = 0.
//
// Each wall / room keeps a signature string. sync() rebuilds only the elements
// whose signature changed, so editing one wall never rebuilds the whole scene.

import * as THREE from 'three';
import { wallLength, wallPieces } from './geometry.js';
import { FURNITURE, MATERIALS } from './model.js';

const EDGE_COLOR = 0x111111;
const SELECT_COLOR = 0x0047ff;

export class BuildingGenerator {
  constructor(scene) {
    this.root = new THREE.Group();
    this.root.name = 'building';
    scene.add(this.root);
    this.walls = new Map();      // id -> { sig, group }
    this.rooms = new Map();      // key -> { sig, group }
    this.items = new Map();      // furniture id -> { sig, group }
    this.showCeilings = false;
    this.selection = null;
    this._materials = new Map();
    this._edgeMaterial = new THREE.LineBasicMaterial({ color: EDGE_COLOR });
    this._selectMaterial = new THREE.MeshStandardMaterial({ color: SELECT_COLOR, roughness: 0.6 });
    this._glass = new THREE.MeshStandardMaterial({ color: 0x9fc6ff, transparent: true, opacity: 0.35, roughness: 0.05 });
    this._door = new THREE.MeshStandardMaterial({ color: 0x8a5a2b, roughness: 0.8 });
    this._floor = new THREE.MeshStandardMaterial({ color: 0xd9d4c7, roughness: 0.95 });
    this._ceiling = new THREE.MeshStandardMaterial({ color: 0xffffff, transparent: true, opacity: 0.5, side: THREE.DoubleSide });
    this.stats = { lastRebuilt: 0, totalRebuilt: 0 };
  }

  _material(key) {
    if (!this._materials.has(key)) {
      const color = new THREE.Color(MATERIALS[key]?.color || '#b9b6ae');
      this._materials.set(key, new THREE.MeshStandardMaterial({ color, roughness: 0.85 }));
    }
    return this._materials.get(key);
  }

  /** Bring the 3D scene in line with the model. Returns the number of rebuilt elements. */
  sync(model) {
    let rebuilt = 0;
    const seen = new Set();
    for (const w of model.walls.values()) {
      seen.add(w.id);
      const ext = model.wallEndExtensions(w.id);
      const openings = model.openingsOf(w.id);
      const sig = JSON.stringify([w.start, w.end, w.height, w.thickness, w.material, ext, openings]);
      const cached = this.walls.get(w.id);
      if (cached && cached.sig === sig) continue;
      if (cached) this._dispose(cached.group);
      const group = this._buildWall(w, openings, ext);
      this.root.add(group);
      this.walls.set(w.id, { sig, group });
      rebuilt++;
    }
    for (const [id, cached] of this.walls) {
      if (!seen.has(id)) {
        this._dispose(cached.group);
        this.walls.delete(id);
        rebuilt++;
      }
    }

    const roomSeen = new Set();
    for (const r of model.rooms) {
      roomSeen.add(r.key);
      const height = Math.max(...r.wallIds.map((id) => model.getWall(id)?.height || model.settings.wallHeight));
      const sig = JSON.stringify([r.boundary, height, model.settings.floorThickness, this.showCeilings]);
      const cached = this.rooms.get(r.key);
      if (cached && cached.sig === sig) {
        cached.group.userData.elementId = r.id;
        continue;
      }
      if (cached) this._dispose(cached.group);
      const group = this._buildRoom(r, height, model.settings.floorThickness);
      this.root.add(group);
      this.rooms.set(r.key, { sig, group });
      rebuilt++;
    }
    for (const [key, cached] of this.rooms) {
      if (!roomSeen.has(key)) {
        this._dispose(cached.group);
        this.rooms.delete(key);
        rebuilt++;
      }
    }
    const itemSeen = new Set();
    for (const f of model.furniture.values()) {
      itemSeen.add(f.id);
      const sig = JSON.stringify(f);
      const cached = this.items.get(f.id);
      if (cached && cached.sig === sig) continue;
      if (cached) this._dispose(cached.group);
      const group = this._buildFurniture(f);
      this.root.add(group);
      this.items.set(f.id, { sig, group });
      rebuilt++;
    }
    for (const [id, cached] of this.items) {
      if (!itemSeen.has(id)) {
        this._dispose(cached.group);
        this.items.delete(id);
        rebuilt++;
      }
    }
    this.stats.lastRebuilt = rebuilt;
    this.stats.totalRebuilt += rebuilt;
    this.setSelection(this.selection);
    return rebuilt;
  }

  setShowCeilings(on, model) {
    this.showCeilings = on;
    this.sync(model);
  }

  _buildWall(w, openings, ext) {
    const group = new THREE.Group();
    group.name = `wall:${w.id}`;
    group.userData = { elementId: w.id, kind: 'wall', material: w.material };
    const len = wallLength(w);
    const mat = this._material(w.material);
    for (const p of wallPieces(len, w.height, openings, ext.start, ext.end)) {
      const box = new THREE.BoxGeometry(p.s1 - p.s0, p.z1 - p.z0, w.thickness);
      const mesh = new THREE.Mesh(box, mat);
      mesh.position.set((p.s0 + p.s1) / 2, (p.z0 + p.z1) / 2, 0);
      mesh.castShadow = mesh.receiveShadow = true;
      mesh.userData = { elementId: w.id, kind: 'wall', piece: true };
      const edges = new THREE.LineSegments(new THREE.EdgesGeometry(box), this._edgeMaterial);
      edges.position.copy(mesh.position);
      group.add(mesh, edges);
    }
    for (const o of openings) {
      const isDoor = o.type === 'door';
      const geo = new THREE.BoxGeometry(o.width - 0.02, o.height - 0.02, isDoor ? 0.04 : 0.02);
      const mesh = new THREE.Mesh(geo, isDoor ? this._door : this._glass);
      mesh.position.set(o.offset, o.sill + o.height / 2, 0);
      mesh.userData = { elementId: o.id, kind: 'opening' };
      group.add(mesh);
      if (!isDoor) {
        const sill = new THREE.Mesh(new THREE.BoxGeometry(o.width, 0.04, w.thickness + 0.06), mat);
        sill.position.set(o.offset, o.sill - 0.02, 0);
        sill.userData = { elementId: o.id, kind: 'opening' };
        group.add(sill);
      }
    }
    // Local X runs along the wall from its start; rotate so that X follows (dx, dz).
    group.position.set(w.start.x, 0, w.start.y);
    group.rotation.y = -Math.atan2(w.end.y - w.start.y, w.end.x - w.start.x);
    return group;
  }

  _buildRoom(room, height, floorThickness) {
    const group = new THREE.Group();
    group.name = `room:${room.key}`;
    group.userData = { elementId: room.id, kind: 'room' };
    const shape = new THREE.Shape(room.boundary.map((p) => new THREE.Vector2(p.x, p.y)));
    const slab = new THREE.ExtrudeGeometry(shape, { depth: floorThickness, bevelEnabled: false });
    // Shape lies in XY; rotate +90° about X so (x, y) → (x, 0, y) and extrusion points down.
    const floor = new THREE.Mesh(slab, this._floor);
    floor.rotation.x = Math.PI / 2;
    floor.receiveShadow = true;
    floor.userData = { elementId: room.id, kind: 'room' };
    group.add(floor);
    if (this.showCeilings) {
      const ceiling = new THREE.Mesh(new THREE.ShapeGeometry(shape), this._ceiling);
      ceiling.rotation.x = Math.PI / 2;
      ceiling.position.y = height;
      ceiling.userData = { elementId: room.id, kind: 'room' };
      group.add(ceiling);
    }
    return group;
  }

  _buildFurniture(f) {
    const group = new THREE.Group();
    group.name = `item:${f.id}`;
    group.userData = { elementId: f.id, kind: 'furniture', color: FURNITURE[f.type].color };
    const mat = this._itemMaterial(FURNITURE[f.type].color);
    const add = (w, h, d, x, y, z) => {
      const geo = new THREE.BoxGeometry(w, h, d);
      const mesh = new THREE.Mesh(geo, mat);
      mesh.position.set(x, y, z);
      mesh.castShadow = mesh.receiveShadow = true;
      mesh.userData = { elementId: f.id, kind: 'furniture', piece: true };
      const edges = new THREE.LineSegments(new THREE.EdgesGeometry(geo), this._edgeMaterial);
      edges.position.copy(mesh.position);
      group.add(mesh, edges);
    };
    if (f.type === 'stairs') {
      const steps = Math.max(2, Math.round(f.h / 0.18));       // ~18 cm risers
      const run = f.d / steps, rise = f.h / steps;
      for (let i = 0; i < steps; i++) add(f.w, rise * (i + 1), run, 0, (rise * (i + 1)) / 2, -f.d / 2 + run * (i + 0.5));
    } else {
      add(f.w, f.h, f.d, 0, f.h / 2, 0);
    }
    group.position.set(f.x, 0, f.y);
    group.rotation.y = -(f.rotation * Math.PI) / 180;
    return group;
  }

  _itemMaterial(color) {
    const key = `item:${color}`;
    if (!this._materials.has(key)) this._materials.set(key, new THREE.MeshStandardMaterial({ color: new THREE.Color(color), roughness: 0.8 }));
    return this._materials.get(key);
  }

  /** Elements of the change waiting for ACCEPT / REJECT are drawn green. */
  setPending(ids) {
    this.pendingIds = ids && ids.size ? ids : null;
    this.setSelection(this.selection);
  }

  setSelection(selection) {
    this.selection = selection;
    this._pendingMaterial ??= new THREE.MeshStandardMaterial({ color: '#19c25a', roughness: 0.6, transparent: true, opacity: 0.8 });
    const pending = (id) => this.pendingIds?.has(id);
    for (const [id, { group }] of this.items) {
      const selected = selection?.kind === 'furniture' && selection.id === id;
      const material = pending(id) ? this._pendingMaterial : selected ? this._selectMaterial : this._itemMaterial(group.userData.color);
      for (const obj of group.children) if (obj.isMesh) obj.material = material;
    }
    for (const [id, { group }] of this.walls) {
      const selected = selection?.kind === 'wall' && selection.id === id;
      const material = pending(id) ? this._pendingMaterial : selected ? this._selectMaterial : this._material(group.userData.material);
      for (const obj of group.children) {
        if (obj.isMesh && obj.userData.piece) obj.material = material;
        if (obj.isMesh && obj.userData.kind === 'opening') {
          obj.userData.base ??= obj.material;
          obj.material = pending(obj.userData.elementId) ? this._pendingMaterial : obj.userData.base;
        }
      }
    }
  }

  /** Bounding box of the building in metres (for camera framing). */
  bounds() {
    const box = new THREE.Box3().setFromObject(this.root);
    return box.isEmpty() ? null : box;
  }

  _dispose(group) {
    this.root.remove(group);
    group.traverse((obj) => {
      if (obj.geometry) obj.geometry.dispose();
    });
  }
}

