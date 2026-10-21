// Three.js viewport: renderer, camera, lights, picking, and pointer input for 3D.
// Changing the camera never changes the model: dimensions live in the model (metres).

import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { axisLock } from './object_manipulation.js';

export class SceneManager {
  constructor(container) {
    this.container = container;
    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color('#f4f1ea');
    this.camera = new THREE.PerspectiveCamera(45, 1, 0.05, 500);
    this.camera.position.set(9, 9, 13);

    this.renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    this.renderer.shadowMap.enabled = true;
    container.appendChild(this.renderer.domElement);

    this.controls = new OrbitControls(this.camera, this.renderer.domElement);
    this.controls.target.set(2, 0, 2);
    this.controls.maxPolarAngle = Math.PI * 0.495;   // stay above the ground
    this.controls.addEventListener('change', () => this.invalidate());

    const hemi = new THREE.HemisphereLight(0xffffff, 0xb8b2a4, 1.6);
    const sun = new THREE.DirectionalLight(0xffffff, 2.2);
    sun.position.set(12, 20, 8);
    sun.castShadow = true;
    sun.shadow.mapSize.set(2048, 2048);
    Object.assign(sun.shadow.camera, { left: -30, right: 30, top: 30, bottom: -30 });
    this.scene.add(hemi, sun);

    const grid = new THREE.GridHelper(60, 60, 0x111111, 0xc9c4b8);   // 1 m squares
    grid.position.y = 0.001;
    this.scene.add(grid);
    const ground = new THREE.Mesh(new THREE.PlaneGeometry(200, 200), new THREE.ShadowMaterial({ opacity: 0.18 }));
    ground.rotation.x = -Math.PI / 2;
    ground.receiveShadow = true;
    this.scene.add(ground);

    this.raycaster = new THREE.Raycaster();
    this.groundPlane = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0);
    this.pickRoot = null;
    this._dirty = true;
    new ResizeObserver(() => this.resize()).observe(container);
    this.resize();
    const loop = () => {
      if (this._dirty) {
        this._dirty = false;
        this.renderer.render(this.scene, this.camera);
      }
      requestAnimationFrame(loop);
    };
    requestAnimationFrame(loop);
  }

  invalidate() {
    this._dirty = true;
  }

  resize() {
    const r = this.container.getBoundingClientRect();
    const w = Math.max(10, r.width), h = Math.max(10, r.height);
    this.renderer.setSize(w, h, false);
    this.renderer.domElement.style.width = `${w}px`;
    this.renderer.domElement.style.height = `${h}px`;
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.invalidate();
  }

  _ndc(sx, sy) {
    const r = this.renderer.domElement.getBoundingClientRect();
    return new THREE.Vector2((sx / r.width) * 2 - 1, -(sy / r.height) * 2 + 1);
  }

  /** Element under a viewport-local pixel: { elementId, kind } or null. */
  pick(sx, sy) {
    if (!this.pickRoot) return null;
    this.raycaster.setFromCamera(this._ndc(sx, sy), this.camera);
    const hits = this.raycaster.intersectObjects(this.pickRoot.children, true);
    for (const hit of hits) {   // edge lines are skipped; only solid meshes are pickable
      if (hit.object.isMesh && hit.object.userData.elementId) {
        return { elementId: hit.object.userData.elementId, kind: hit.object.userData.kind };
      }
    }
    return null;
  }

  /** Plan coordinates (metres) of the ground point under a viewport-local pixel. */
  groundPoint(sx, sy) {
    this.raycaster.setFromCamera(this._ndc(sx, sy), this.camera);
    const p = new THREE.Vector3();
    return this.raycaster.ray.intersectPlane(this.groundPlane, p) ? { x: p.x, y: p.z } : null;
  }

  /** Orbit around the target (degrees). Used by hand gestures. */
  orbitBy(dAzimuthDeg, dPolarDeg) {
    const offset = this.camera.position.clone().sub(this.controls.target);
    const sph = new THREE.Spherical().setFromVector3(offset);
    sph.theta -= THREE.MathUtils.degToRad(dAzimuthDeg);
    sph.phi = THREE.MathUtils.clamp(sph.phi - THREE.MathUtils.degToRad(dPolarDeg), 0.05, this.controls.maxPolarAngle);
    offset.setFromSpherical(sph);
    this.camera.position.copy(this.controls.target).add(offset);
    this.camera.lookAt(this.controls.target);
    this.controls.update();
    this.invalidate();
  }

  zoomBy(factor) {
    const offset = this.camera.position.clone().sub(this.controls.target);
    const len = THREE.MathUtils.clamp(offset.length() / factor, 1, 200);
    offset.setLength(len);
    this.camera.position.copy(this.controls.target).add(offset);
    this.controls.update();
    this.invalidate();
  }

  frame(box) {
    if (!box) return;
    const center = box.getCenter(new THREE.Vector3());
    const size = box.getSize(new THREE.Vector3()).length();
    this.controls.target.copy(center);
    const dir = new THREE.Vector3(0.55, 0.65, 0.85).normalize();
    this.camera.position.copy(center).add(dir.multiplyScalar(Math.max(6, size * 1.2)));
    this.controls.update();
    this.invalidate();
  }
}

/**
 * Pointer behaviour inside the 3D viewport, shared by mouse and hand:
 * - press on a wall (select tool) → select it and drag it across the ground plane
 * - press on anything else → select / deselect; with a hand, dragging orbits the camera
 * Mouse orbiting, panning and zooming are handled by OrbitControls.
 */
export class Viewport3DInput {
  constructor({ sceneManager, state, manipulator }) {
    this.sm = sceneManager;
    this.state = state;
    this.manip = manipulator;
    this.press = null;
  }

  pointerDown(sx, sy, { source = 'mouse', angle = null } = {}) {
    const hit = this.sm.pick(sx, sy);
    this.press = { sx, sy, source, angle0: angle, hit, moved: false, ground: this.sm.groundPoint(sx, sy) };
    if (hit) {
      const kind = hit.kind === 'opening' ? 'opening' : hit.kind;
      this.state.select({ kind, id: hit.elementId });
      const movable = (kind === 'wall' || kind === 'furniture') && (this.state.tool === 'select' || this.state.tool === 'rotate');
      if (movable && this.manip.model.isLocked({ kind, id: hit.elementId })) {
        this.manip.notify('Locked. Press UNLOCK in the action bar to move it.', 'error');
      } else if (movable) {
        this.press.drag = this.state.tool === 'rotate' ? 'rotate' : 'move';
        this.sm.controls.enabled = false;   // a mouse drag now moves the wall instead of orbiting
      }
    }
    return Boolean(this.press.drag);
  }

  pointerMove(sx, sy, { angle = null, shift = false } = {}) {
    const p = this.press;
    if (!p) return;
    const dx = sx - p.sx, dy = sy - p.sy;
    if (!p.moved && Math.hypot(dx, dy) > 5) {
      p.moved = true;
      if (p.drag) this.manip.begin(p.drag === 'rotate' ? 'Rotate' : 'Move');
    }
    if (!p.moved) return;
    if (p.drag === 'move' && p.ground) {
      const g = this.sm.groundPoint(sx, sy);
      if (!g) return;
      let mx = g.x - p.ground.x, my = g.y - p.ground.y;
      if (this.state.axisLock && !shift) [mx, my] = axisLock(p, mx, my);
      if (this.state.snapGrid) {
        const s = this.state.gridSize;
        mx = Math.round(mx / s) * s;
        my = Math.round(my / s) * s;
      }
      this.manip.translate({ kind: p.hit.kind, id: p.hit.elementId }, mx, my);
    } else if (p.drag === 'rotate') {
      const deg = angle != null && p.angle0 != null ? angle - p.angle0 : dx * 0.5;
      const snapped = this.state.snapAngles ? Math.round(deg / 15) * 15 : deg;
      if (p.hit.kind === 'furniture') this.manip.rotateFurniture(p.hit.elementId, snapped);
      else this.manip.rotate(p.hit.elementId, snapped);
    } else if (p.source === 'hand') {
      // Hand drag on empty space or a non-movable element orbits the camera.
      this.sm.orbitBy((sx - (p.lastX ?? p.sx)) * 0.4, (sy - (p.lastY ?? p.sy)) * 0.3);
      p.lastX = sx;
      p.lastY = sy;
    }
  }

  pointerUp() {
    const p = this.press;
    this.press = null;
    this.sm.controls.enabled = true;
    if (!p) return;
    if (p.drag && p.moved) this.manip.end();
    if (!p.hit && !p.moved) this.state.select(null);
  }

  pointerCancel() {
    if (this.press?.drag && this.press.moved) this.manip.cancel();
    this.press = null;
    this.sm.controls.enabled = true;
  }
}
