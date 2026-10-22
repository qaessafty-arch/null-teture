// ============================================================================
// AETHER NEURAL SUBSTRATE - 3D WEBGL HERO ENGINE (Three.js)
// ============================================================================

(function() {
  const container = document.getElementById('hero-canvas-container');
  const canvas = document.getElementById('hero-canvas');
  if (!container || !canvas) return;

  // Scene, Camera, Renderer
  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(50, container.clientWidth / container.clientHeight, 0.1, 1000);
  camera.position.z = 28;

  const renderer = new THREE.WebGLRenderer({
    canvas: canvas,
    antialias: true,
    alpha: true,
    powerPreference: 'high-performance'
  });
  renderer.setSize(container.clientWidth, container.clientHeight);
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));

  // State
  let mouseX = 0;
  let mouseY = 0;
  let targetRotationX = 0;
  let targetRotationY = 0;
  let isDragging = false;
  let previousMousePosition = { x: 0, y: 0 };
  let rippleTime = 999;
  let rippleOrigin = new THREE.Vector3(0, 0, 0);

  // Groups
  const worldGroup = new THREE.Group();
  scene.add(worldGroup);

  // 1. NEURAL PARTICLE CLOUD (Torus Knot + Hypersphere Shell)
  const particleCount = 2800;
  const geometry = new THREE.BufferGeometry();
  const positions = new Float32Array(particleCount * 3);
  const originalPositions = new Float32Array(particleCount * 3);
  const colors = new Float32Array(particleCount * 3);
  const sizes = new Float32Array(particleCount);
  const randomSpeeds = new Float32Array(particleCount);

  // Palette
  const colorCyan = new THREE.Color(0x06b6d4);
  const colorViolet = new THREE.Color(0x8b5cf6);
  const colorMagenta = new THREE.Color(0xf43f5e);
  const colorWhite = new THREE.Color(0xffffff);

  for (let i = 0; i < particleCount; i++) {
    const i3 = i * 3;
    let x, y, z;

    if (i < 1800) {
      // Torus knot mathematical distribution
      const u = (i / 1800) * Math.PI * 2 * 3;
      const p = 3;
      const q = 4;
      const r = 8 + Math.sin(u * 5) * 1.5;
      
      const phi = (u * p);
      const theta = (u * q);

      x = (r + 3.2 * Math.cos(theta)) * Math.cos(phi) + (Math.random() - 0.5) * 1.6;
      y = (r + 3.2 * Math.cos(theta)) * Math.sin(phi) + (Math.random() - 0.5) * 1.6;
      z = 4.5 * Math.sin(theta) + (Math.random() - 0.5) * 1.6;
    } else {
      // Outer spherical aura cloud
      const radius = 12 + Math.random() * 4.5;
      const theta = Math.random() * Math.PI * 2;
      const phi = Math.acos(2 * Math.random() - 1);

      x = radius * Math.sin(phi) * Math.cos(theta);
      y = radius * Math.sin(phi) * Math.sin(theta);
      z = radius * Math.cos(phi);
    }

    positions[i3] = x;
    positions[i3 + 1] = y;
    positions[i3 + 2] = z;

    originalPositions[i3] = x;
    originalPositions[i3 + 1] = y;
    originalPositions[i3 + 2] = z;

    // Color gradient mapping
    const ratio = (x + 12) / 24;
    const mixed = new THREE.Color();
    if (ratio < 0.5) {
      mixed.lerpColors(colorCyan, colorViolet, ratio * 2);
    } else {
      mixed.lerpColors(colorViolet, colorMagenta, (ratio - 0.5) * 2);
    }

    if (Math.random() > 0.94) {
      mixed.lerp(colorWhite, 0.85);
    }

    colors[i3] = mixed.r;
    colors[i3 + 1] = mixed.g;
    colors[i3 + 2] = mixed.b;

    sizes[i] = Math.random() * 2.5 + 1.2;
    randomSpeeds[i] = Math.random() * 0.02 + 0.005;
  }

  geometry.setAttribute('position', new THREE.BufferAttribute(positions, 3));
  geometry.setAttribute('color', new THREE.BufferAttribute(colors, 3));
  geometry.setAttribute('size', new THREE.BufferAttribute(sizes, 1));

  // Custom particle texture creation (soft round glow)
  function createParticleTexture() {
    const pCanvas = document.createElement('canvas');
    pCanvas.width = 64;
    pCanvas.height = 64;
    const ctx = pCanvas.getContext('2d');
    const grad = ctx.createRadialGradient(32, 32, 0, 32, 32, 32);
    grad.addColorStop(0, 'rgba(255,255,255,1)');
    grad.addColorStop(0.2, 'rgba(196,181,253,0.8)');
    grad.addColorStop(0.6, 'rgba(139,92,246,0.3)');
    grad.addColorStop(1, 'rgba(0,0,0,0)');
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, 64, 64);
    return new THREE.CanvasTexture(pCanvas);
  }

  const particleMaterial = new THREE.PointsMaterial({
    size: 0.65,
    vertexColors: true,
    map: createParticleTexture(),
    transparent: true,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
    opacity: 0.9
  });

  const particleSystem = new THREE.Points(geometry, particleMaterial);
  worldGroup.add(particleSystem);

  // 2. INNER QUANTUM GEOMETRY (Dual concentric wireframes)
  const innerGeo = new THREE.IcosahedronGeometry(4.2, 1);
  const innerMat = new THREE.MeshBasicMaterial({
    color: 0x8b5cf6,
    wireframe: true,
    transparent: true,
    opacity: 0.28,
    blending: THREE.AdditiveBlending
  });
  const innerMesh = new THREE.Mesh(innerGeo, innerMat);
  worldGroup.add(innerMesh);

  const coreGeo = new THREE.IcosahedronGeometry(2.2, 2);
  const coreMat = new THREE.MeshBasicMaterial({
    color: 0x06b6d4,
    wireframe: true,
    transparent: true,
    opacity: 0.45,
    blending: THREE.AdditiveBlending
  });
  const coreMesh = new THREE.Mesh(coreGeo, coreMat);
  worldGroup.add(coreMesh);

  // 3. AMBIENT GLOW RINGS (Orbital horizons)
  const ringGeo = new THREE.RingGeometry(8.5, 8.6, 64);
  const ringMat = new THREE.MeshBasicMaterial({
    color: 0x8b5cf6,
    side: THREE.DoubleSide,
    transparent: true,
    opacity: 0.22,
    blending: THREE.AdditiveBlending
  });
  const orbitRing1 = new THREE.Mesh(ringGeo, ringMat);
  orbitRing1.rotation.x = Math.PI / 2.8;
  worldGroup.add(orbitRing1);

  const ringGeo2 = new THREE.RingGeometry(11.8, 11.9, 64);
  const ringMat2 = new THREE.MeshBasicMaterial({
    color: 0x06b6d4,
    side: THREE.DoubleSide,
    transparent: true,
    opacity: 0.16,
    blending: THREE.AdditiveBlending
  });
  const orbitRing2 = new THREE.Mesh(ringGeo2, ringMat2);
  orbitRing2.rotation.x = -Math.PI / 3.4;
  orbitRing2.rotation.y = Math.PI / 6;
  worldGroup.add(orbitRing2);

  // Mouse Interaction Listeners
  window.addEventListener('mousemove', (e) => {
    const rect = container.getBoundingClientRect();
    const x = e.clientX - rect.left;
    const y = e.clientY - rect.top;
    mouseX = (x / rect.width) * 2 - 1;
    mouseY = -(y / rect.height) * 2 + 1;

    if (isDragging) {
      const deltaX = e.clientX - previousMousePosition.x;
      const deltaY = e.clientY - previousMousePosition.y;
      worldGroup.rotation.y += deltaX * 0.005;
      worldGroup.rotation.x += deltaY * 0.005;
      previousMousePosition = { x: e.clientX, y: e.clientY };
    }
  });

  container.addEventListener('mousedown', (e) => {
    isDragging = true;
    previousMousePosition = { x: e.clientX, y: e.clientY };
  });

  window.addEventListener('mouseup', () => {
    isDragging = false;
  });

  // Shockwave Click Ripple
  container.addEventListener('click', (e) => {
    rippleTime = 0;
    // Map click to 3D world approximate
    const rect = container.getBoundingClientRect();
    const nx = ((e.clientX - rect.left) / rect.width) * 2 - 1;
    const ny = -((e.clientY - rect.top) / rect.height) * 2 + 1;
    rippleOrigin.set(nx * 10, ny * 10, 0);

    // Visual feedback in status badge
    const badge = document.getElementById('telemetry-status-badge');
    if (badge) {
      badge.classList.add('scale-105');
      setTimeout(() => badge.classList.remove('scale-105'), 200);
    }
  });

  // Touch Support
  container.addEventListener('touchmove', (e) => {
    if (e.touches.length > 0) {
      const touch = e.touches[0];
      const rect = container.getBoundingClientRect();
      mouseX = ((touch.clientX - rect.left) / rect.width) * 2 - 1;
      mouseY = -((touch.clientY - rect.top) / rect.height) * 2 + 1;
    }
  }, { passive: true });

  // Window Resize
  function onResize() {
    if (!container || !renderer || !camera) return;
    const width = container.clientWidth;
    const height = container.clientHeight;
    camera.aspect = width / height;
    camera.updateProjectionMatrix();
    renderer.setSize(width, height);
  }
  window.addEventListener('resize', onResize);

  // Scroll Parallax
  let scrollY = 0;
  window.addEventListener('scroll', () => {
    scrollY = window.scrollY;
  }, { passive: true });

  // ANIMATION LOOP
  let clock = new THREE.Clock();

  function animate() {
    requestAnimationFrame(animate);
    const elapsedTime = clock.getElapsedTime();

    // Auto-rotation + Mouse Parallax Lerping
    targetRotationY = mouseX * 0.45;
    targetRotationX = -mouseY * 0.35;

    if (!isDragging) {
      worldGroup.rotation.y += 0.0035;
      worldGroup.rotation.x += (targetRotationX - worldGroup.rotation.x) * 0.05;
      worldGroup.position.x += (mouseX * 1.5 - worldGroup.position.x) * 0.04;
      worldGroup.position.y += (mouseY * 1.2 - worldGroup.position.y) * 0.04;
    }

    // Scroll recess
    worldGroup.position.z = -Math.min(scrollY * 0.02, 12);
    worldGroup.rotation.z = scrollY * 0.0005;

    // Inner wireframes counter-rotation & pulsing
    innerMesh.rotation.y -= 0.007;
    innerMesh.rotation.x += 0.004;
    const pulseScale = 1 + Math.sin(elapsedTime * 2.5) * 0.08;
    innerMesh.scale.set(pulseScale, pulseScale, pulseScale);

    coreMesh.rotation.y += 0.012;
    coreMesh.rotation.z -= 0.008;

    orbitRing1.rotation.z += 0.002;
    orbitRing2.rotation.z -= 0.003;

    // Dynamic wave ripples on particles
    const pos = geometry.attributes.position.array;
    rippleTime += 0.035;

    for (let i = 0; i < particleCount; i++) {
      const i3 = i * 3;
      const ox = originalPositions[i3];
      const oy = originalPositions[i3 + 1];
      const oz = originalPositions[i3 + 2];

      // Subtle breathing harmonic wave
      const wave = Math.sin(elapsedTime * 1.8 + ox * 0.2 + oy * 0.2) * 0.22;
      pos[i3] = ox + (ox / 10) * wave;
      pos[i3 + 1] = oy + (oy / 10) * wave;
      pos[i3 + 2] = oz + (oz / 10) * wave;

      // Click shockwave expansion
      if (rippleTime < 4.0) {
        const dx = ox - rippleOrigin.x;
        const dy = oy - rippleOrigin.y;
        const dist = Math.sqrt(dx * dx + dy * dy);
        const waveRadius = rippleTime * 7.5;
        const diff = Math.abs(dist - waveRadius);

        if (diff < 3.0) {
          const force = (1.0 - diff / 3.0) * Math.sin(diff * Math.PI) * 1.8;
          pos[i3] += (dx / (dist + 0.001)) * force;
          pos[i3 + 1] += (dy / (dist + 0.001)) * force;
          pos[i3 + 2] += force * 1.5;
        }
      }
    }
    geometry.attributes.position.needsUpdate = true;

    renderer.render(scene, camera);
  }

  animate();
})();
