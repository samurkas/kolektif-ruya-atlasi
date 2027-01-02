/* Kolektif Rüya Atlası — Yerel Three.js WebGL 3B Galaksi Motoru */
(function () {
  "use strict";

  const canvas = document.getElementById("galaxy-canvas");
  const renderer = new THREE.WebGLRenderer({
    canvas,
    antialias: true,
    alpha: false,
    powerPreference: "high-performance",
  });
  renderer.setClearColor(0x060814, 1.0);
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setSize(window.innerWidth, window.innerHeight);

  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(
    52,
    window.innerWidth / Math.max(window.innerHeight, 1),
    0.5,
    1400
  );

  // Orbit durumu (küresel koordinatlar)
  const orbit = {
    theta: 0.6,
    phi: 1.18,
    radius: 260,
    target: new THREE.Vector3(0, 0, 0),
    autoRotate: true,
  };

  let cameraAnim = null;
  let pointsMesh = null;
  let pointsMaterial = null;
  let starPositions = null; // Float32Array (N * 3)
  let starYears = null; // Float32Array (N)
  let starFlags = null; // Float32Array (N)
  let starTopics = null; // Float32Array (N)
  let topicColorsCache = null; // Float32Array (N * 3)
  let eraColorsCache = null; // Float32Array (N * 3)
  let displayColors = null; // Float32Array (N * 3)
  let starCount = 0;

  let backgroundStars = null;
  const twinGroup = new THREE.Group();
  const focusGroup = new THREE.Group();
  const constellationGroup = new THREE.Group();
  let twinCurve = null;
  let flowParticles = [];
  let focusRingMesh = null;

  scene.add(twinGroup);
  scene.add(focusGroup);
  scene.add(constellationGroup);

  const activeFilter = {
    minYear: 1900,
    maxYear: 2020,
    cohortMask: 63,
    colorByEra: 0.0,
    personalOnly: 0.0,
    selectedTopicId: -1,
  };

  let pendingBase64Chunks = [];

  window.addEventListener("error", (e) => {
    postMessageToFlutter({
      type: "js_error",
      message: (e && e.message) ? String(e.message) : "WebGL sahne hatası",
    });
  });

  function postMessageToFlutter(payload) {
    try {
      if (window.DreamGalaxyChannel && window.DreamGalaxyChannel.postMessage) {
        window.DreamGalaxyChannel.postMessage(JSON.stringify(payload));
      }
    } catch (_) {}
  }

  // 64x64 yumuşak radyal parlama yıldız dokusu
  function createStarTexture() {
    const size = 64;
    const texCanvas = document.createElement("canvas");
    texCanvas.width = size;
    texCanvas.height = size;
    const ctx = texCanvas.getContext("2d");
    const c = size / 2;
    const grad = ctx.createRadialGradient(c, c, 0, c, c, c);
    grad.addColorStop(0.0, "rgba(255, 255, 255, 1.0)");
    grad.addColorStop(0.22, "rgba(255, 250, 232, 0.90)");
    grad.addColorStop(0.50, "rgba(210, 228, 255, 0.34)");
    grad.addColorStop(1.0, "rgba(0, 0, 0, 0.0)");
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, size, size);
    const tex = new THREE.CanvasTexture(texCanvas);
    tex.needsUpdate = true;
    return tex;
  }

  const starTexture = createStarTexture();

  // Arka plan uzak yıldız tozu
  function createBackdropStars() {
    const count = 900;
    const pos = new Float32Array(count * 3);
    for (let i = 0; i < count; i++) {
      const r = 320 + Math.random() * 290;
      const t = Math.random() * Math.PI * 2;
      const p = Math.acos(2 * Math.random() - 1);
      pos[i * 3] = r * Math.sin(p) * Math.cos(t);
      pos[i * 3 + 1] = r * Math.cos(p);
      pos[i * 3 + 2] = r * Math.sin(p) * Math.sin(t);
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute("position", new THREE.BufferAttribute(pos, 3));
    const mat = new THREE.PointsMaterial({
      color: 0xaab8ff,
      map: starTexture,
      size: 2.2,
      transparent: true,
      opacity: 0.40,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
    });
    backgroundStars = new THREE.Points(geo, mat);
    scene.add(backgroundStars);
  }
  createBackdropStars();

  function hexToRgb(hex) {
    const clean = (hex || "#f5c451").replace("#", "");
    const num = parseInt(clean, 16);
    if (isNaN(num)) return [0.96, 0.77, 0.32];
    return [
      ((num >> 16) & 255) / 255.0,
      ((num >> 8) & 255) / 255.0,
      (num & 255) / 255.0,
    ];
  }

  function eraToRgb(year) {
    const t = Math.max(0, Math.min(1, (year - 1900) / 120.0));
    if (t < 0.5) {
      const k = t * 2.0;
      return [0.42 + 0.08 * k, 0.38 + 0.50 * k, 0.96 - 0.05 * k];
    } else {
      const k = (t - 0.5) * 2.0;
      return [0.50 + 0.48 * k, 0.88 - 0.25 * k, 0.91 - 0.60 * k];
    }
  }

  function base64ToUint8(b64) {
    const bin = atob(b64);
    const len = bin.length;
    const out = new Uint8Array(len);
    for (let i = 0; i < len; i++) {
      out[i] = bin.charCodeAt(i);
    }
    return out;
  }

  function beginBinaryLoad() {
    pendingBase64Chunks = [];
  }

  function appendBinaryChunk(chunk) {
    if (chunk) {
      pendingBase64Chunks.push(chunk);
    }
  }

  function finishBinaryLoad(topicsList) {
    const joined = pendingBase64Chunks.join("");
    pendingBase64Chunks = [];
    loadBinaryBase64(joined, topicsList);
  }

  function applyColorsFromFilter() {
    if (!pointsMesh || !displayColors || !topicColorsCache || !eraColorsCache) return;
    const useEra = activeFilter.colorByEra > 0.5;
    const src = useEra ? eraColorsCache : topicColorsCache;
    const personalOnly = activeFilter.personalOnly > 0.5;
    const minY = activeFilter.minYear;
    const maxY = activeFilter.maxYear;
    const mask = Math.round(activeFilter.cohortMask);
    const selTopic = Math.round(activeFilter.selectedTopicId);

    for (let i = 0; i < starCount; i++) {
      const y = starYears[i];
      const f = Math.round(starFlags[i]);
      const t = Math.round(starTopics[i]);
      const active =
        !personalOnly &&
        y >= minY &&
        y <= maxY &&
        ((f & mask) !== 0) &&
        (selTopic < 0 || t === selTopic);

      const j = i * 3;
      if (active) {
        displayColors[j] = src[j];
        displayColors[j + 1] = src[j + 1];
        displayColors[j + 2] = src[j + 2];
      } else {
        displayColors[j] = 0.022;
        displayColors[j + 1] = 0.028;
        displayColors[j + 2] = 0.050;
      }
    }
    pointsMesh.geometry.attributes.color.needsUpdate = true;
  }

  function loadBinaryBase64(b64Drmg, topicsList) {
    const bytes = base64ToUint8(b64Drmg);
    const bd = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    if (bytes.byteLength < 16) return;

    const magic =
      String.fromCharCode(bytes[0]) +
      String.fromCharCode(bytes[1]) +
      String.fromCharCode(bytes[2]) +
      String.fromCharCode(bytes[3]);
    const version = bd.getUint32(4, true);
    const count = bd.getUint32(8, true);
    const stride = bd.getUint32(12, true);
    if (magic !== "DRMG" || version !== 1 || stride !== 20) {
      console.error("Geçersiz DRMG başlığı:", magic, version, stride);
      return;
    }

    const topicColorMap = {};
    if (Array.isArray(topicsList)) {
      for (const t of topicsList) {
        topicColorMap[t.topic_id] = hexToRgb(t.color_hex);
      }
    }

    starCount = count;
    starPositions = new Float32Array(count * 3);
    starYears = new Float32Array(count);
    starFlags = new Float32Array(count);
    starTopics = new Float32Array(count);
    topicColorsCache = new Float32Array(count * 3);
    eraColorsCache = new Float32Array(count * 3);
    displayColors = new Float32Array(count * 3);

    for (let i = 0; i < count; i++) {
      const off = 16 + i * stride;
      const x = bd.getFloat32(off, true);
      const y = bd.getFloat32(off + 4, true);
      const z = bd.getFloat32(off + 8, true);
      const topicId = bd.getUint16(off + 12, true);
      const flags = bd.getUint16(off + 14, true);
      const year = bd.getUint16(off + 16, true);

      const j = i * 3;
      starPositions[j] = x;
      starPositions[j + 1] = y;
      starPositions[j + 2] = z;
      starTopics[i] = topicId;
      starFlags[i] = flags;
      starYears[i] = year;

      const tc = topicColorMap[topicId] || [0.96, 0.77, 0.32];
      topicColorsCache[j] = tc[0];
      topicColorsCache[j + 1] = tc[1];
      topicColorsCache[j + 2] = tc[2];

      const ec = eraToRgb(year);
      eraColorsCache[j] = ec[0];
      eraColorsCache[j + 1] = ec[1];
      eraColorsCache[j + 2] = ec[2];
    }

    if (pointsMesh) {
      scene.remove(pointsMesh);
      pointsMesh.geometry.dispose();
      pointsMaterial.dispose();
    }

    const geo = new THREE.BufferGeometry();
    geo.setAttribute("position", new THREE.BufferAttribute(starPositions, 3));
    geo.setAttribute("color", new THREE.BufferAttribute(displayColors, 3));

    pointsMaterial = new THREE.PointsMaterial({
      size: 1.85,
      map: starTexture,
      vertexColors: true,
      transparent: true,
      opacity: 0.80,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
      sizeAttenuation: true,
    });

    pointsMesh = new THREE.Points(geo, pointsMaterial);
    pointsMesh.frustumCulled = false;
    scene.add(pointsMesh);

    applyColorsFromFilter();
    postMessageToFlutter({ type: "galaxy_loaded", count });
  }

  function updateFilter(filterObj) {
    Object.assign(activeFilter, filterObj || {});
    applyColorsFromFilter();
  }

  function clearGroup(group) {
    while (group.children.length > 0) {
      const child = group.children.pop();
      if (child.geometry) child.geometry.dispose();
      if (child.material) child.material.dispose();
    }
  }

  function flyCameraTo(targetVec, targetRadius, thetaOpt, phiOpt) {
    orbit.autoRotate = false;
    cameraAnim = {
      startTime: performance.now(),
      duration: 1150,
      fromTarget: orbit.target.clone(),
      toTarget: targetVec.clone(),
      fromRadius: orbit.radius,
      toRadius: targetRadius,
      fromTheta: orbit.theta,
      toTheta: thetaOpt !== undefined ? thetaOpt : orbit.theta + 0.35,
      fromPhi: orbit.phi,
      toPhi: phiOpt !== undefined ? phiOpt : orbit.phi,
    };
  }

  function createGlowSphere(pos, colorHex, radius, opacity, additive) {
    const geo = new THREE.SphereGeometry(radius, 18, 18);
    const mat = new THREE.MeshBasicMaterial({
      color: colorHex,
      transparent: true,
      opacity: opacity !== undefined ? opacity : 0.96,
      depthWrite: !additive,
      blending: additive ? THREE.AdditiveBlending : THREE.NormalBlending,
    });
    const m = new THREE.Mesh(geo, mat);
    m.position.set(pos[0], pos[1], pos[2]);
    return m;
  }

  function focusStar(x, y, z) {
    clearGroup(focusGroup);
    focusRingMesh = null;

    const core = createGlowSphere([x, y, z], 0x4deeea, 0.65, 0.96, false);
    focusGroup.add(core);
    focusGroup.add(createGlowSphere([x, y, z], 0x4deeea, 1.35, 0.25, true));

    const ringGeo = new THREE.RingGeometry(1.3, 1.65, 48);
    const ringMat = new THREE.MeshBasicMaterial({
      color: 0xf5c451,
      side: THREE.DoubleSide,
      transparent: true,
      opacity: 0.88,
    });
    focusRingMesh = new THREE.Mesh(ringGeo, ringMat);
    focusRingMesh.position.set(x, y, z);
    focusGroup.add(focusRingMesh);

    flyCameraTo(new THREE.Vector3(x, y - 4, z), 95);
  }

  function showTwinConnection(userPos, twinPos) {
    clearGroup(twinGroup);
    clearGroup(focusGroup);
    focusRingMesh = null;
    flowParticles = [];
    twinCurve = null;

    const uVec = new THREE.Vector3(userPos[0], userPos[1], userPos[2]);
    const tVec = new THREE.Vector3(twinPos[0], twinPos[1], twinPos[2]);

    twinGroup.add(createGlowSphere(userPos, 0xffffff, 0.75, 0.98, false));
    twinGroup.add(createGlowSphere(userPos, 0x4deeea, 1.45, 0.28, true));
    twinGroup.add(createGlowSphere(twinPos, 0xf5c451, 0.85, 0.98, false));
    twinGroup.add(createGlowSphere(twinPos, 0xf5c451, 1.65, 0.30, true));

    // Parlayan altın kavisli bağ ışını
    const mid = uVec.clone().lerp(tVec, 0.5);
    const dist = uVec.distanceTo(tVec);
    mid.y += Math.max(8, dist * 0.22);
    twinCurve = new THREE.QuadraticBezierCurve3(uVec, mid, tVec);
    const pts = twinCurve.getPoints(56);
    const lineGeo = new THREE.BufferGeometry().setFromPoints(pts);
    const lineMat = new THREE.LineBasicMaterial({
      color: 0xf5c451,
      transparent: true,
      opacity: 0.90,
    });
    twinGroup.add(new THREE.Line(lineGeo, lineMat));

    // Kavis üzerinde yıldızdan yıldıza akan 8 küçük ışık parçacığı
    for (let i = 0; i < 8; i++) {
      const pGeo = new THREE.SphereGeometry(0.30, 10, 10);
      const pMat = new THREE.MeshBasicMaterial({
        color: i % 2 === 0 ? 0xfff5cc : 0x4deeea,
        transparent: true,
        opacity: 0.95,
      });
      const pMesh = new THREE.Mesh(pGeo, pMat);
      twinGroup.add(pMesh);
      flowParticles.push({ mesh: pMesh, offset: i / 8.0 });
    }

    const center = uVec.clone().lerp(tVec, 0.5).add(new THREE.Vector3(0, -5, 0));
    flyCameraTo(center, Math.max(95, Math.min(185, dist * 2.1)));
  }

  function setPersonalConstellation(entries) {
    clearGroup(constellationGroup);
    if (!Array.isArray(entries) || entries.length === 0) return;

    const linePts = [];
    for (const e of entries) {
      const p = new THREE.Vector3(e.x, e.y, e.z);
      linePts.push(p);
      constellationGroup.add(createGlowSphere([e.x, e.y, e.z], 0x4deeea, 0.55, 0.94, false));
      constellationGroup.add(createGlowSphere([e.x, e.y, e.z], 0x4deeea, 1.05, 0.22, true));
    }

    if (linePts.length >= 2) {
      const lineGeo = new THREE.BufferGeometry().setFromPoints(linePts);
      const lineMat = new THREE.LineBasicMaterial({
        color: 0x4deeea,
        transparent: true,
        opacity: 0.55,
      });
      constellationGroup.add(new THREE.Line(lineGeo, lineMat));
    }
  }

  function resetCamera() {
    clearGroup(twinGroup);
    clearGroup(focusGroup);
    focusRingMesh = null;
    flowParticles = [];
    twinCurve = null;
    orbit.autoRotate = true;
    flyCameraTo(new THREE.Vector3(0, 0, 0), 260, orbit.theta, 1.18);
  }

  // Ekran-uzayı hızlı yıldız seçici (24px içinde kameraya en yakın yıldız)
  function pickStarAtScreen(clientX, clientY) {
    if (!starPositions || starCount === 0 || activeFilter.personalOnly > 0.5) return -1;
    const width = window.innerWidth;
    const height = window.innerHeight;
    const proj = new THREE.Vector3();
    let bestId = -1;
    let bestScore = Infinity;
    const maxDistSq = 24 * 24;

    for (let i = 0; i < starCount; i++) {
      const y = starYears[i];
      if (y < activeFilter.minYear || y > activeFilter.maxYear) continue;
      if ((Math.round(starFlags[i]) & Math.round(activeFilter.cohortMask)) === 0) continue;
      if (
        activeFilter.selectedTopicId >= 0 &&
        Math.round(starTopics[i]) !== Math.round(activeFilter.selectedTopicId)
      ) {
        continue;
      }

      proj.set(
        starPositions[i * 3],
        starPositions[i * 3 + 1],
        starPositions[i * 3 + 2]
      );
      proj.project(camera);
      if (proj.z < -1 || proj.z > 1) continue;

      const sx = (proj.x * 0.5 + 0.5) * width;
      const sy = (-proj.y * 0.5 + 0.5) * height;
      const dx = sx - clientX;
      const dy = sy - clientY;
      const dSq = dx * dx + dy * dy;
      if (dSq < maxDistSq) {
        const score = proj.z * 1000.0 + dSq * 0.05;
        if (score < bestScore) {
          bestScore = score;
          bestId = i;
        }
      }
    }
    return bestId;
  }

  let isDragging = false;
  let movedDist = 0;
  let lastX = 0;
  let lastY = 0;
  let pinchStartDist = 0;
  let pinchStartRadius = 260;

  function updateCameraFromOrbit() {
    const sp = Math.sin(orbit.phi);
    camera.position.set(
      orbit.target.x + orbit.radius * sp * Math.sin(orbit.theta),
      orbit.target.y + orbit.radius * Math.cos(orbit.phi),
      orbit.target.z + orbit.radius * sp * Math.cos(orbit.theta)
    );
    camera.lookAt(orbit.target);
  }

  canvas.addEventListener("pointerdown", (e) => {
    isDragging = true;
    movedDist = 0;
    lastX = e.clientX;
    lastY = e.clientY;
    orbit.autoRotate = false;
    cameraAnim = null;
  });

  canvas.addEventListener("pointermove", (e) => {
    if (!isDragging) return;
    const dx = e.clientX - lastX;
    const dy = e.clientY - lastY;
    movedDist += Math.hypot(dx, dy);
    lastX = e.clientX;
    lastY = e.clientY;
    orbit.theta -= dx * 0.0055;
    orbit.phi = Math.max(0.18, Math.min(Math.PI - 0.18, orbit.phi - dy * 0.0055));
  });

  canvas.addEventListener("pointerup", (e) => {
    isDragging = false;
    if (movedDist < 7) {
      const picked = pickStarAtScreen(e.clientX, e.clientY);
      if (picked >= 0) {
        focusStar(
          starPositions[picked * 3],
          starPositions[picked * 3 + 1],
          starPositions[picked * 3 + 2]
        );
        postMessageToFlutter({ type: "star_tapped", dreamId: picked });
      }
    }
  });

  canvas.addEventListener(
    "wheel",
    (e) => {
      e.preventDefault();
      orbit.radius = Math.max(45, Math.min(480, orbit.radius + e.deltaY * 0.18));
    },
    { passive: false }
  );

  canvas.addEventListener(
    "touchstart",
    (e) => {
      if (e.touches.length === 2) {
        isDragging = false;
        const dx = e.touches[0].clientX - e.touches[1].clientX;
        const dy = e.touches[0].clientY - e.touches[1].clientY;
        pinchStartDist = Math.hypot(dx, dy);
        pinchStartRadius = orbit.radius;
      }
    },
    { passive: true }
  );

  canvas.addEventListener(
    "touchmove",
    (e) => {
      if (e.touches.length === 2 && pinchStartDist > 0) {
        const dx = e.touches[0].clientX - e.touches[1].clientX;
        const dy = e.touches[0].clientY - e.touches[1].clientY;
        const dist = Math.hypot(dx, dy);
        const ratio = pinchStartDist / Math.max(dist, 1);
        orbit.radius = Math.max(45, Math.min(480, pinchStartRadius * ratio));
      }
    },
    { passive: true }
  );

  function handleResize() {
    const w = window.innerWidth;
    const h = Math.max(window.innerHeight, 1);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    renderer.setSize(w, h);
  }

  window.addEventListener("resize", handleResize);
  if (typeof ResizeObserver !== "undefined" && document.body) {
    new ResizeObserver(handleResize).observe(document.body);
  }
  setTimeout(handleResize, 300);

  function animate(now) {
    requestAnimationFrame(animate);
    const tSec = now * 0.001;
    if (pointsMaterial) {
      pointsMaterial.opacity = 0.76 + 0.06 * Math.sin(tSec * 1.4);
    }

    if (twinCurve && flowParticles.length > 0) {
      for (const fp of flowParticles) {
        const u = (tSec * 0.28 + fp.offset) % 1.0;
        const pt = twinCurve.getPoint(u);
        fp.mesh.position.copy(pt);
      }
    }

    if (focusRingMesh) {
      focusRingMesh.lookAt(camera.position);
      const pulse = 1.0 + 0.16 * Math.sin(tSec * 3.5);
      focusRingMesh.scale.set(pulse, pulse, 1.0);
    }

    if (cameraAnim) {
      const t = Math.min(1, (now - cameraAnim.startTime) / cameraAnim.duration);
      const ease = t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
      orbit.target.lerpVectors(cameraAnim.fromTarget, cameraAnim.toTarget, ease);
      orbit.radius = cameraAnim.fromRadius + (cameraAnim.toRadius - cameraAnim.fromRadius) * ease;
      orbit.theta = cameraAnim.fromTheta + (cameraAnim.toTheta - cameraAnim.fromTheta) * ease;
      orbit.phi = cameraAnim.fromPhi + (cameraAnim.toPhi - cameraAnim.fromPhi) * ease;
      if (t >= 1) cameraAnim = null;
    } else if (orbit.autoRotate) {
      orbit.theta += 0.0011;
    }

    if (backgroundStars) {
      backgroundStars.rotation.y += 0.00018;
    }

    updateCameraFromOrbit();
    renderer.render(scene, camera);
  }
  requestAnimationFrame(animate);

  window.DreamGalaxy = {
    beginBinaryLoad,
    appendBinaryChunk,
    finishBinaryLoad,
    loadBinaryBase64,
    updateFilter,
    focusStar,
    showTwinConnection,
    setPersonalConstellation,
    resetCamera,
  };

  postMessageToFlutter({ type: "viewer_ready" });
})();
