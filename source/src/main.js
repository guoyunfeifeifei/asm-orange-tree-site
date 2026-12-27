import './style.css';
import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { createSharedUniforms } from './shaders.js';
import { loadTreeFromUrl } from './tree.js';
import { createEnvironment } from './environment.js';

// Tree-only stage. Nothing here but the orange tree, its light and a shadow floor.
const params = new URLSearchParams(location.search);
const qp = (k, d = null) => (params.has(k) ? params.get(k) : d);
const TREE_URL = qp('tree', 'tree.manifest.json?edition=1');
const FREEZE = qp('freeze') === '1';
const VIEW_IDS = ['hero', 'canopy', 'fruit', 'blossom'];

let renderer, scene, camera, composer, bloomPass, controls, tree, env, shared;
let sharedTime = parseFloat(qp('t', '1.25')) || 1.25;
let clockLast = performance.now();
let raf = 0;

const UP = new THREE.Vector3(0, 1, 0);

function computeViewPreset(id) {
  const aspect = camera.aspect;
  const f = (deg) => Math.tan(THREE.MathUtils.degToRad(deg) / 2);
  const a = tree.anchors;
  const crown = new THREE.Vector3(a.crown[0], a.crown[1], a.crown[2]);

  if (id === 'hero') {
    const portrait = aspect < 0.85;
    const target = new THREE.Vector3(0.06, portrait ? 2.52 : 2.46, 0.0);
    const offset = new THREE.Vector3(4.35, 2.05, 8.85);
    const fov = portrait ? 46 : 34;
    const dist = offset.length();
    const fit = Math.min(2.6, Math.max(1, (portrait ? 2.86 : 3.30) / (dist * f(fov) * aspect)));
    // on tall screens pull back mostly horizontally, keeping the camera low & intimate
    if (portrait) offset.y *= 1 + 0.16 * (fit - 1);
    return { pos: target.clone().addScaledVector(offset, fit), target, fov };
  }
  if (id === 'canopy') {
    const target = new THREE.Vector3(0.15, 3.24, 0.0);
    const offset = new THREE.Vector3(4.35, 1.65, 5.85);
    const fov = 33;
    const dist = offset.length();
    const fit = Math.min(2.1, Math.max(1, 2.25 / (dist * f(fov) * aspect)));
    return { pos: target.clone().addScaledVector(offset, fit), target, fov };
  }
  if (id === 'fruit') {
    const anchor = new THREE.Vector3(a.fruit[0], a.fruit[1], a.fruit[2]);
    const n = anchor.clone().sub(crown).normalize();
    const right = new THREE.Vector3().crossVectors(n, UP).normalize();
    const pos = anchor.clone()
      .addScaledVector(n, 0.95)
      .addScaledVector(right, 0.14)
      .addScaledVector(UP, 0.11);
    const target = anchor.clone().addScaledVector(UP, -0.004);
    return { pos, target, fov: 30 };
  }
  // blossom
  const anchor = new THREE.Vector3(a.blossom[0], a.blossom[1], a.blossom[2]);
  const n = anchor.clone().sub(crown).normalize();
  const right = new THREE.Vector3().crossVectors(n, UP).normalize();
  const pos = anchor.clone()
    .addScaledVector(n, 0.56)
    .addScaledVector(right, -0.04)
    .addScaledVector(UP, 0.075);
  return { pos, target: anchor.clone(), fov: 28 };
}

function applyPreset(preset) {
  camera.position.copy(preset.pos);
  camera.fov = preset.fov;
  camera.updateProjectionMatrix();
  controls.target.copy(preset.target);
  controls.update();
}

let currentView = 'hero';

function setView(id, { instant = true } = {}) {
  if (!VIEW_IDS.includes(id) || !tree) return false;
  currentView = id;
  const preset = computeViewPreset(id);
  if (instant) {
    applyPreset(preset);
    return true;
  }
  // smooth flight for programmatic use
  fly = {
    t: 0, dur: 1.25,
    fromPos: camera.position.clone(), fromTarget: controls.target.clone(), fromFov: camera.fov,
    toPos: preset.pos.clone(), toTarget: preset.target.clone(), toFov: preset.fov,
  };
  return true;
}
let fly = null;

function resize() {
  if (!renderer) return;
  const w = window.innerWidth, h = window.innerHeight;
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
  renderer.setSize(w, h, false);
  if (composer) composer.setSize(w, h);
  if (bloomPass) bloomPass.resolution.set(w, h);
}

async function init() {
  const marks = {};
  const tMark = (k) => { marks[k] = Math.round(performance.now()); };
  tMark('start');
  const canvas = document.getElementById('stage');
  const w = window.innerWidth, h = window.innerHeight;

  renderer = new THREE.WebGLRenderer({ canvas, antialias: false, alpha: false, powerPreference: 'high-performance', stencil: false });
  const dprParam = qp('dpr');
  const dpr = dprParam ? parseFloat(dprParam) : Math.min(window.devicePixelRatio || 1, 2);
  renderer.setPixelRatio(dpr);
  renderer.setSize(w, h, false);
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.05;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;

  scene = new THREE.Scene();
  camera = new THREE.PerspectiveCamera(34, w / h, 0.04, 400);

  shared = createSharedUniforms();
  shared.uTime.value = sharedTime;
  shared.uWind.value = 1;

  tree = await loadTreeFromUrl(TREE_URL, shared);
  scene.add(tree.group);
  tMark('treeLoaded');
  env = createEnvironment(scene, renderer, tree.materials, shared);
  tMark('environment');

  // HDR + MSAA target → gentle bloom → ACES filmic output
  const rt = new THREE.WebGLRenderTarget(Math.floor(w * dpr), Math.floor(h * dpr), {
    type: THREE.HalfFloatType, samples: 4, depthBuffer: true, stencilBuffer: false,
  });
  composer = new EffectComposer(renderer, rt);
  composer.setPixelRatio(dpr);
  composer.setSize(w, h);
  composer.addPass(new RenderPass(scene, camera));
  bloomPass = new UnrealBloomPass(new THREE.Vector2(w, h), 0.16, 0.58, 0.88);
  bloomPass.enabled = qp('bloom') !== '0';
  composer.addPass(bloomPass);
  composer.addPass(new OutputPass());

  controls = new OrbitControls(camera, canvas);
  controls.enableDamping = true;
  controls.dampingFactor = 0.06;
  controls.rotateSpeed = 0.55;
  controls.zoomSpeed = 0.8;
  controls.enablePan = false;
  controls.minDistance = 0.42;
  controls.maxDistance = 24;
  controls.minPolarAngle = 0.16;
  controls.maxPolarAngle = 1.555;
  controls.autoRotate = qp('autorotate') !== '0';
  controls.autoRotateSpeed = 0.24;

  const wanted = qp('view', 'hero');
  currentView = VIEW_IDS.includes(wanted) ? wanted : 'hero';
  if (controls.autoRotate && currentView !== 'hero' && currentView !== 'canopy') {
    // macro views start still; user can still drag
    controls.autoRotate = qp('autorotate') === '1';
  }
  applyPreset(computeViewPreset(currentView));

  window.addEventListener('resize', resize);
  document.addEventListener('visibilitychange', () => { clockLast = performance.now(); });

  tMark('composer');
  // render once immediately so the first visible frame is complete
  composer.render();
  tMark('firstFrame');
  window.__orangea.timings = marks;
  window.__orangea.tree = tree;
  window.__orangea.scene = scene;
  window.__orangea.THREE = THREE;
  window.__orangea.ready = true;

  clockLast = performance.now();
  raf = requestAnimationFrame(frame);
}

function frame(now) {
  raf = requestAnimationFrame(frame);
  const dt = Math.min(0.05, Math.max(0, (now - clockLast) / 1000));
  clockLast = now;
  if (!FREEZE) {
    sharedTime += dt;
    shared.uTime.value = sharedTime;
  }
  if (fly) {
    fly.t += dt;
    const k = Math.min(1, fly.t / fly.dur);
    const e = k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2;
    camera.position.lerpVectors(fly.fromPos, fly.toPos, e);
    controls.target.lerpVectors(fly.fromTarget, fly.toTarget, e);
    camera.fov = THREE.MathUtils.lerp(fly.fromFov, fly.toFov, e);
    camera.updateProjectionMatrix();
    camera.lookAt(controls.target);
    if (k >= 1) fly = null;
  } else {
    controls.update();
  }
  env.update(sharedTime);
  renderer.info.reset();
  composer.render();
}

window.__orangea = {
  ready: false, error: null,
  setView(id, opts = {}) { return setView(id, { instant: opts.instant !== false }); },
  setAutoRotate(v) { if (controls) controls.autoRotate = !!v; },
  setWind(v) { if (shared) shared.uWind.value = v ? 1 : 0; },
  setTime(t) { sharedTime = t; if (shared) shared.uTime.value = t; if (composer) composer.render(); },
  getStats() {
    if (!tree) return null;
    return {
      seed: tree.seed, tris: tree.totalTris, verts: tree.totalVerts, bytes: tree.bytesTotal,
      branches: tree.stats[0], leaves: tree.stats[1], fruits: tree.stats[2], blossoms: tree.stats[3],
      buds: tree.stats[4], calyx: tree.stats[9], view: currentView, time: sharedTime, freeze: FREEZE,
      wind: shared ? shared.uWind.value > 0.5 : false, orbit: controls ? controls.autoRotate : false,
    };
  },
  getCamera() {
    if (!camera) return null;
    return { pos: camera.position.toArray(), target: controls.target.toArray(), fov: camera.fov, autoRotate: controls.autoRotate };
  },
  getAnchors() { return tree ? tree.anchors : null; },
  debug() {
    return {
      calls: renderer ? renderer.info.render.calls : 0,
      tris: renderer ? renderer.info.render.triangles : 0,
      bloom: bloomPass ? bloomPass.enabled : false,
      chunks: tree ? tree.chunks : [],
    };
  },
};

init().catch((err) => {
  console.error('[orangEA] init failed', err);
  window.__orangea.error = String(err && err.stack ? err.stack : err);
});
