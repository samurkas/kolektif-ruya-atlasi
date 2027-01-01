/* Kolektif Rüya Atlası — Yerel Three.js WebGL Özel GLSL Shader 3B Galaksi Motoru */
(function () {
  "use strict";

  const canvas = document.getElementById("galaxy-canvas");
  const renderer = new THREE.WebGLRenderer({
    canvas,
    antialias: true,
    alpha: true,
    powerPreference: "high-performance",
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setSize(window.innerWidth, window.innerHeight);

  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(
    52,
    window.innerWidth / Math.max(window.innerHeight, 1),
    0.5,
    1200
  );

  // Orbit durumu (küresel koordinatlar)
  const orbit = {
    theta: 0.6,
    phi: 1.18,
    radius: 215,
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
  let starCount = 0;

  let backgroundStars = null;
  let twinGroup = new THREE.Group();
  let focusGroup = new THREE.Group();
  let constellationGroup = new THREE.Group();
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

  // Arka plan uzak yıldız tozu
  function createBackdropStars() {
    const count = 1100;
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
      size: 1.15,
      transparent: true,
      opacity: 0.35,
      depthWrite: false,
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
      return [0.42 + 0.08 * k, 0.38 + 0.5 * k, 0.96 - 0.05 * k];
    } else {
      const k = (t - 0.5) * 2.0;
      return [0.5 + 0.48 * k, 0.88 - 0.25 * k, 0.91 - 0.6 * k];
    }
  }

  const VERTEX_SHADER = `
    attribute vec3 aTopicColor;
    attribute vec3 aEraColor;
    attribute float aYear;
    attribute float aCohortFlags;
    attribute float aTopicId;
    attribute float aSeed;

    uniform float uTime;
    uniform float uMinYear;
    uniform float uMaxYear;
    uniform float uCohortMask;
    uniform float uColorByEra;
    uniform float uPersonalOnly;
    uniform float uSelectedTopicId;
    uniform float uPixelRatio;
    uniform float uDensityScale;

    varying vec3 vColor;
    varying float vAlpha;

    float matchesMask(float flags, float mask) {
      float f = floor(flags + 0.5);
      float m = floor(mask + 0.5);
      if (m >= 62.5) return 1.0;
      float hit = 0.0;
      for (int b = 0; b < 6; b++) {
        float p = pow(2.0, float(b));
        float fb = floor(mod(f / p, 2.0));
        float mb = floor(mod(m / p, 2.0));
        if (fb >= 0.5 && mb >= 0.5) {
          hit = 1.0;
        }
      }
      return hit;
    }

    void main() {
      vec4 mvPos = modelViewMatrix * vec4(position, 1.0);
      float dist = max(-mvPos.z, 1.0);

      float yearOk = (aYear >= uMinYear && aYear <= uMaxYear) ? 1.0 : 0.0;
      float maskOk = matchesMask(aCohortFlags, uCohortMask);
      float topicOk = (uSelectedTopicId < -0.5 || abs(aTopicId - uSelectedTopicId) < 0.25) ? 1.0 : 0.0;
      float active = yearOk * maskOk * topicOk * (1.0 - uPersonalOnly);

      float twinkle = 0.86 + 0.14 * sin(uTime * 1.9 + aSeed * 6.2831);
      vColor = mix(aTopicColor, aEraColor, uColorByEra);

      float activeAlpha = mix(0.62, 0.92, uDensityScale);
      vAlpha = active > 0.5 ? (activeAlpha * twinkle) : (uPersonalOnly > 0.5 ? 0.025 : 0.035);

      float baseSize = active > 0.5
        ? (mix(4.2, 6.8, uDensityScale) + 1.6 * aSeed)
        : 2.2;
      gl_PointSize = clamp((baseSize * uPixelRatio * 200.0) / dist, 2.0, 28.0);
      gl_Position = projectionMatrix * mvPos;
    }
  `;

  const FRAGMENT_SHADER = `
    varying vec3 vColor;
    varying float vAlpha;

    void main() {
      vec2 uv = gl_PointCoord - vec2(0.5);
      float d = length(uv);
      if (d > 0.5) discard;
      float core = smoothstep(0.5, 0.02, d);
      float glow = pow(core, 2.3);
      vec3 finalColor = mix(vColor, vec3(1.0, 0.99, 0.95), glow * 0.52);
      gl_FragColor = vec4(finalColor, glow * vAlpha);
    }
  `;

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

    const topicColors = new Float32Array(count * 3);
    const eraColors = new Float32Array(count * 3);
    const seeds = new Float32Array(count);

    for (let i = 0; i < count; i++) {
      const off = 16 + i * stride;
      const x = bd.getFloat32(off, true);
      const y = bd.getFloat32(off + 4, true);
      const z = bd.getFloat32(off + 8, true);
      const topicId = bd.getUint16(off + 12, true);
      const flags = bd.getUint16(off + 14, true);
      const year = bd.getUint16(off + 16, true);

      starPositions[i * 3] = x;
      starPositions[i * 3 + 1] = y;
      starPositions[i * 3 + 2] = z;
      starTopics[i] = topicId;
      starFlags[i] = flags;
      starYears[i] = year;

      const tc = topicColorMap[topicId] || [0.96, 0.77, 0.32];
      topicColors[i * 3] = tc[0];
      topicColors[i * 3 + 1] = tc[1];
      topicColors[i * 3 + 2] = tc[2];

      const ec = eraToRgb(year);
      eraColors[i * 3] = ec[0];
      eraColors[i * 3 + 1] = ec[1];
      eraColors[i * 3 + 2] = ec[2];

      seeds[i] = ((i * 2654435761) % 1000) / 1000.0;
    }

    if (pointsMesh) {
      scene.remove(pointsMesh);
      pointsMesh.geometry.dispose();
      pointsMaterial.dispose();
    }

    const densityScale = Math.max(0.32, Math.min(1.0, Math.sqrt(1800 / Math.max(count, 1))));

    const geo = new THREE.BufferGeometry();
    geo.setAttribute("position", new THREE.BufferAttribute(starPositions, 3));
    geo.setAttribute("aTopicColor", new THREE.BufferAttribute(topicColors, 3));
    geo.setAttribute("aEraColor", new THREE.BufferAttribute(eraColors, 3));
    geo.setAttribute("aYear", new THREE.BufferAttribute(starYears, 1));
    geo.setAttribute("aCohortFlags", new THREE.BufferAttribute(starFlags, 1));
    geo.setAttribute("aTopicId", new THREE.BufferAttribute(starTopics, 1));
    geo.setAttribute("aSeed", new THREE.BufferAttribute(seeds, 1));

    pointsMaterial = new THREE.ShaderMaterial({
      uniforms: {
        uTime: { value: 0 },
        uMinYear: { value: activeFilter.minYear },
        uMaxYear: { value: activeFilter.maxYear },
        uCohortMask: { value: activeFilter.cohortMask },
        uColorByEra: { value: activeFilter.colorByEra },
        uPersonalOnly: { value: activeFilter.personalOnly },
        uSelectedTopicId: { value: activeFilter.selectedTopicId },
        uPixelRatio: { value: Math.min(window.devicePixelRatio || 1, 2) },
        uDensityScale: { value: densityScale },
      },
      vertexShader: VERTEX_SHADER,
      fragmentShader: FRAGMENT_SHADER,
      transparent: true,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
    });

    pointsMesh = new THREE.Points(geo, pointsMaterial);
    scene.add(pointsMesh);
    postMessageToFlutter({ type: "galaxy_loaded", count });
  }

  function updateFilter(filterObj) {
    Object.assign(activeFilter, filterObj || {});
    if (!pointsMaterial) return;
    const u = pointsMaterial.uniforms;
    u.uMinYear.value = activeFilter.minYear;
    u.uMaxYear.value = activeFilter.maxYear;
    u.uCohortMask.value = activeFilter.cohortMask;
    u.uColorByEra.value = activeFilter.colorByEra;
    u.uPersonalOnly.value = activeFilter.personalOnly;
    u.uSelectedTopicId.value = activeFilter.selectedTopicId;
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

  function createGlowSphere(pos, colorHex, radius) {
    const geo = new THREE.SphereGeometry(radius, 18, 18);
    const mat = new THREE.MeshBasicMaterial({
      color: colorHex,
      transparent: true,
      opacity: 0.96,
    });
    const m = new THREE.Mesh(geo, mat);
    m.position.set(pos[0], pos[1], pos[2]);
    return m;
  }

  function focusStar(x, y, z) {
    clearGroup(focusGroup);
    focusRingMesh = null;

    const core = createGlowSphere([x, y, z], 0x4deeea, 1.5);
    focusGroup.add(core);

    const ringGeo = new THREE.RingGeometry(2.6, 3.6, 32);
    const ringMat = new THREE.MeshBasicMaterial({
      color: 0xf5c451,
      side: THREE.DoubleSide,
      transparent: true,
      opacity: 0.92,
    });
    focusRingMesh = new THREE.Mesh(ringGeo, ringMat);
    focusRingMesh.position.set(x, y, z);
    focusGroup.add(focusRingMesh);

    flyCameraTo(new THREE.Vector3(x, y, z), 78);
  }

  function showTwinConnection(userPos, twinPos) {
    clearGroup(twinGroup);
    clearGroup(focusGroup);
    focusRingMesh = null;
    flowParticles = [];
    twinCurve = null;

    const uVec = new THREE.Vector3(userPos[0], userPos[1], userPos[2]);
    const tVec = new THREE.Vector3(twinPos[0], twinPos[1], twinPos[2]);

    twinGroup.add(createGlowSphere(userPos, 0xffffff, 2.0));
    twinGroup.add(createGlowSphere(twinPos, 0xf5c451, 2.25));

    // Parlayan altın kavisli bağ ışını
    const mid = uVec.clone().lerp(tVec, 0.5);
    const dist = uVec.distanceTo(tVec);
    mid.y += Math.max(10, dist * 0.22);
    twinCurve = new THREE.QuadraticBezierCurve3(uVec, mid, tVec);
    const pts = twinCurve.getPoints(56);
    const lineGeo = new THREE.BufferGeometry().setFromPoints(pts);
    const lineMat = new THREE.LineBasicMaterial({
      color: 0xf5c451,
      transparent: true,
      opacity: 0.92,
    });
    twinGroup.add(new THREE.Line(lineGeo, lineMat));

    // Kavis üzerinde yıldızdan yıldıza akan 6 parlak parçacık
    for (let i = 0; i < 6; i++) {
      const pGeo = new THREE.SphereGeometry(0.95, 10, 10);
      const pMat = new THREE.MeshBasicMaterial({
        color: i % 2 === 0 ? 0xfff5cc : 0x4deeea,
        transparent: true,
        opacity: 0.95,
      });
      const pMesh = new THREE.Mesh(pGeo, pMat);
      twinGroup.add(pMesh);
      flowParticles.push({ mesh: pMesh, offset: i / 6.0 });
    }

    const center = uVec.clone().lerp(tVec, 0.5);
    flyCameraTo(center, Math.max(58, Math.min(148, dist * 1.65)));
  }

  function setPersonalConstellation(entries) {
    clearGroup(constellationGroup);
    if (!Array.isArray(entries) || entries.length === 0) return;

    const linePts = [];
    for (const e of entries) {
      const p = new THREE.Vector3(e.x, e.y, e.z);
      linePts.push(p);
      constellationGroup.add(createGlowSphere([e.x, e.y, e.z], 0x4deeea, 1.8));
    }

    if (linePts.length >= 2) {
      const lineGeo = new THREE.BufferGeometry().setFromPoints(linePts);
      const lineMat = new THREE.LineBasicMaterial({
        color: 0x4deeea,
        transparent: true,
        opacity: 0.85,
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
    flyCameraTo(new THREE.Vector3(0, 0, 0), 215, orbit.theta, 1.18);
  }

  // Ekran-uzayı hızlı yıldız seçici
  function pickStarAtScreen(clientX, clientY) {
    if (!starPositions || starCount === 0 || activeFilter.personalOnly > 0.5) return -1;
    const width = window.innerWidth;
    const height = window.innerHeight;
    const proj = new THREE.Vector3();
    let bestId = -1;
    let bestDistSq = 28 * 28;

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
      if (dSq < bestDistSq) {
        bestDistSq = dSq;
        bestId = i;
      }
    }
    return bestId;
  }

  let isDragging = false;
  let movedDist = 0;
  let lastX = 0;
  let lastY = 0;
  let pinchStartDist = 0;
  let pinchStartRadius = 215;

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
      orbit.radius = Math.max(42, Math.min(420, orbit.radius + e.deltaY * 0.18));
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
        orbit.radius = Math.max(42, Math.min(420, pinchStartRadius * ratio));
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
    if (pointsMaterial) {
      pointsMaterial.uniforms.uPixelRatio.value = Math.min(window.devicePixelRatio || 1, 2);
    }
  }

  window.addEventListener("resize", handleResize);
  setTimeout(handleResize, 300);

  function animate(now) {
    requestAnimationFrame(animate);
    const tSec = now * 0.001;
    if (pointsMaterial) {
      pointsMaterial.uniforms.uTime.value = tSec;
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
