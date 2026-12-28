import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { SMAAPass } from 'three/addons/postprocessing/SMAAPass.js';
import { N8AOPass } from 'n8ao';
import { loadSky } from './packs.js';
import { createMaterials } from './materials.js';
import { buildHouse, entrance, stairFrame, stairHeights, FT, STOREY } from './house.js';

const $ = (id) => document.getElementById(id);
const EYE = 5.4, RADIUS = 0.62, SPEED = 5.5; // feet, feet per second
const say = (type, data = {}) => window.Delear?.postMessage(JSON.stringify({ type, ...data }));

let renderer, scene, camera, orbit, sun, materials, applyStyle, plan, house, stair;
let composer, ao, pmrem, skyLight, outdoors, probeCam, ticket = 0;
const probes = new Map(); // captured light, by room
let mode = 'dollhouse', level = 0, night = false, style = 'modern', dirty = true;
let here = '';
const lamps = [];
const me = { x: 0, y: 0, z: 0, yaw: 0, pitch: 0 }; // feet
const push = { x: 0, y: 0 }, keys = new Set();

function start() {
  renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  renderer.shadowMap.autoUpdate = false;
  document.body.prepend(renderer.domElement);

  scene = new THREE.Scene();
  pmrem = new THREE.PMREMGenerator(renderer);
  camera = new THREE.PerspectiveCamera(50, 1, 0.08, 400);
  camera.rotation.order = 'YXZ';

  sun = new THREE.DirectionalLight('#fff6ea', 4);
  sun.castShadow = true;
  sun.shadow.mapSize.setScalar(Math.min(4096, renderer.capabilities.maxTextureSize));
  sun.shadow.bias = -0.0003;
  sun.shadow.normalBias = 0.02;
  sun.shadow.radius = 2.5;
  scene.add(sun, sun.target);
  for (let i = 0; i < 5; i++) {
    const l = new THREE.PointLight('#fff3e4', 0, 9, 1.8);
    lamps.push(l);
    scene.add(l);
  }
  const target = new THREE.WebGLCubeRenderTarget(128, { type: THREE.HalfFloatType, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter });
  probeCam = new THREE.CubeCamera(0.1, 200, target);
  scene.add(probeCam);

  composer = new EffectComposer(renderer, new THREE.WebGLRenderTarget(1, 1, { type: THREE.HalfFloatType }));
  ao = new N8AOPass(scene, camera, 1, 1);
  Object.assign(ao.configuration, { aoRadius: 0.7, distanceFalloff: 0.6, intensity: 2.2, halfRes: true, depthAwareUpsampling: true, gammaCorrection: false, color: new THREE.Color('#14110e') });
  ao.setQualityMode('Medium');
  composer.addPass(ao);
  composer.addPass(new OutputPass());
  composer.addPass(new SMAAPass());

  orbit = new OrbitControls(camera, renderer.domElement);
  orbit.enableDamping = true;
  orbit.dampingFactor = 0.08;
  orbit.maxPolarAngle = 1.5;
  orbit.addEventListener('change', () => (dirty = true));
  ({ all: materials, apply: applyStyle } = createMaterials());

  addEventListener('resize', resize);
  addEventListener('keydown', (e) => keys.add(e.key.toLowerCase()));
  addEventListener('keyup', (e) => keys.delete(e.key.toLowerCase()));
  addEventListener('blur', () => keys.clear());
  renderer.domElement.addEventListener('webglcontextlost', (e) => {
    e.preventDefault();
    fail('The 3D view was closed by your phone to free memory. Go back and open it again.');
  });
  lookControls();
  stickControls();
  buttons();
  resize();
  requestAnimationFrame(tick);
}

function fail(message) {
  $('note').textContent = message;
  $('note').hidden = false;
  say('error', { message });
}

async function load(next) {
  const mine = ++ticket;
  const sky = await loadSky();
  skyLight = sky;
  outdoors ??= pmrem.fromEquirectangular(sky.light).texture;
  await applyStyle(next.style);
  const built = await buildHouse(next, materials);
  if (mine !== ticket) return; // a newer design was asked for
  if (house) {
    scene.remove(house.root);
    house.root.traverse((o) => (o.isInstancedMesh ? o.dispose() : o.geometry?.dispose()));
  }
  plan = next;
  level = 0; // the last home may have had more floors
  style = plan.style;
  house = built;
  clearProbes();
  scene.add(house.root);
  const s = plan.floors[0].rooms.find((r) => r.type === 'stair');
  stair = s && { room: s, frame: stairFrame(plan.floors[0], s) };

  const size = Math.hypot(plan.building.w, plan.building.d) * FT;
  const reach = size * 0.62 + 2.5;
  // The sun stands where it would mid-morning, given which way the home faces.
  const bearing = ((130 - plan.facing - 180) * Math.PI) / 180;
  const dir = new THREE.Vector3(Math.sin(bearing), 0.85, -Math.cos(bearing)).normalize();
  sun.target.position.set((plan.building.x + plan.building.w / 2) * FT, 0, (plan.building.y + plan.building.d / 2) * FT);
  sun.position.copy(sun.target.position).addScaledVector(dir, 60);
  Object.assign(sun.shadow.camera, { left: -reach, right: reach, top: reach, bottom: -reach, near: 5, far: 120 });
  sun.shadow.camera.updateProjectionMatrix();

  buttons();
  setLight(false);
  setMode('dollhouse');
  $('note').hidden = true;
  say('ready');
}

function setMode(next) {
  mode = next;
  playTour(false);
  $('fade').style.opacity = 0;
  here = '';
  since = 0;
  if (mode === 'walk') {
    level = 0;
    const e = entrance(plan);
    Object.assign(me, e
      ? { x: e.x + e.dx * 3, z: e.z + e.dz * 3, yaw: Math.atan2(-e.dx, -e.dz) }
      : { x: plan.building.x + plan.building.w / 2, z: plan.building.y + plan.building.d - 5, yaw: 0 }, { y: 0, pitch: -0.05 });
    // Begin with the best view of the room behind the front door.
    const first = plan.floors[0].rooms.find((r) => inside(r, me.x, me.z));
    if (first) visit(0, first);
  } else {
    if (mode === 'outside') level = plan.floors.length - 1;
    frame();
  }
  orbit.enabled = mode !== 'walk';
  camera.fov = mode === 'walk' ? 68 : 45;
  camera.updateProjectionMatrix();
  show();
}

function frame() {
  const b = plan.building, inside = mode === 'dollhouse';
  const h = (inside ? level * STOREY : plan.floors.length * STOREY * 0.45) * FT;
  orbit.target.set((b.x + b.w / 2) * FT, h, (b.y + b.d / 2) * FT);
  // Fit the building across the narrower side of the screen.
  const size = Math.hypot(b.w, b.d) * FT, fit = Math.min(1, camera.aspect * 0.98);
  const dist = (size * (inside ? 1.42 : 1.55) + (inside ? 0 : plan.floors.length)) / fit;
  const v = inside ? new THREE.Vector3(0.28, 1.25, 0.75) : new THREE.Vector3(0.6, 0.2, 1);
  camera.position.copy(orbit.target).addScaledVector(v.normalize(), dist);
  orbit.minDistance = 2;
  orbit.maxDistance = dist * 2;
  orbit.update();
}

function show() {
  renderer.shadowMap.needsUpdate = true;
  const walk = mode === 'walk', outside = mode === 'outside';
  house.floors.forEach((f, i) => {
    f.body.visible = walk || outside || i <= level;
    f.ceiling.visible = walk || outside || i < level;
  });
  house.roof.visible = walk || outside;
  // A flat's lobby and the garden below it are only there to be seen from inside.
  house.site.visible = house.trees.visible = walk || plan.kind !== 'flat';
  const away = outside ? camera.position.distanceTo(orbit.target) : 0; // tall screens stand further back
  scene.background = night ? new THREE.Color(outside ? '#26344f' : '#0d131d') : walk || outside ? skyLight.view : new THREE.Color('#dfe5e8');
  scene.backgroundIntensity = mode === 'walk' ? 0.9 : 1.9;
  scene.fog = walk || outside ? new THREE.Fog(night ? (outside ? '#26344f' : '#0d131d') : mode === 'walk' ? '#c9d6de' : '#b9c4d2', 50 + away, 170 + away) : null;
  scene.traverse((o) => o.userData.styles && (o.visible = o.userData.styles.includes(style)));
  relight();
  $('stick').hidden = $('where').hidden = $('tour').hidden = !walk;
  $('rooms').hidden = true;
  $('hint').hidden = !walk;
  $('styles').hidden = walk;
  $('floors').hidden = plan.floors.length < 2 || outside;
  for (const el of $('modes').children) el.setAttribute('aria-pressed', el.dataset.v === mode);
  for (const el of $('styles').children) el.setAttribute('aria-pressed', el.dataset.v === style);
  markFloor();
  placeLamps();
  dirty = true;
}

function markFloor() {
  for (const el of $('floors').children) el.setAttribute('aria-pressed', +el.dataset.v === level);
}

function setLight(on) {
  night = on;
  $('night').setAttribute('aria-pressed', on);
  sun.intensity = on ? 0.25 : 4.6;
  sun.color.set(on ? '#9db7e0' : '#fff6ea');
  materials.lamp.emissiveIntensity = on ? 5 : 2.2;
  materials.tree.color.set(on ? '#1b2230' : '#fffdf2').multiplyScalar(on ? 1 : 1.9);
}

function clearProbes() {
  for (const t of probes.values()) t.dispose();
  probes.clear();
}

/** Uses open-air light outside, and light captured in the current room inside. */
function relight() {
  if (mode !== 'walk' || !here) {
    scene.environment = outdoors;
    scene.environmentIntensity = night ? (mode === 'outside' ? 0.1 : 0.05) : mode === 'outside' ? 1.05 : 0.85;
    renderer.toneMappingExposure = night ? 1.2 : mode === 'outside' ? 0.92 : 0.85;
    return;
  }
  const room = plan.floors[level].rooms.find((r) => inside(r, me.x, me.z));
  const open = !room || room.type === 'balcony' || room.type === 'parking';
  renderer.toneMappingExposure = night ? 1.35 : open ? 0.72 : 2.2;
  if (open) {
    scene.environment = outdoors;
    scene.environmentIntensity = night ? 0.05 : 0.75;
    return;
  }
  const key = `${level}/${room.id}/${night}/${style}`;
  if (!probes.has(key)) probes.set(key, capture(room));
  scene.environment = probes.get(key).texture;
  scene.environmentIntensity = 1;
}

/**
 * Photographs the room from its centre and uses the picture as its light. Each
 * round adds one more bounce, so sun on the floor warms the walls and ceiling.
 */
function capture(room) {
  const old = [scene.fog, renderer.toneMapping];
  scene.fog = null;
  renderer.toneMapping = THREE.NoToneMapping;
  probeCam.position.set((room.x + room.w / 2) * FT, (level * STOREY + 5) * FT, (room.y + room.d / 2) * FT);
  if (renderer.shadowMap.needsUpdate) scene.updateMatrixWorld();
  let light = null;
  scene.environment = outdoors;
  scene.environmentIntensity = night ? 0.03 : 0.3;
  const seen = scene.backgroundIntensity;
  scene.backgroundIntensity = 5; // the real sky is far brighter than a photo of it
  for (let i = 0; i < 3; i++) {
    probeCam.update(renderer, scene);
    const next = pmrem.fromCubemap(probeCam.renderTarget.texture);
    light?.dispose();
    light = next;
    scene.environment = light.texture;
    scene.environmentIntensity = 1;
  }
  scene.backgroundIntensity = seen;
  [scene.fog, renderer.toneMapping] = old;
  return light;
}

/** The nearest rooms get real lights; more would slow a phone down. */
function placeLamps() {
  if (mode === 'outside' && night) {
    // Garden lights wash the front and the side that faces the viewer.
    const b = plan.building, high = (plan.floors.length * STOREY * 0.55) * FT, front = b.y + b.d;
    [[b.x + b.w * 0.2, front + 6], [b.x + b.w * 0.8, front + 6], [b.x + b.w + 7, b.y + b.d * 0.75], [b.x + b.w + 7, b.y + b.d * 0.2], [b.x + b.w * 0.5, front + 16]].forEach(([x, z], i) => {
      lamps[i].position.set(x * FT, i === 4 ? 1.2 : high, z * FT);
      lamps[i].intensity = i === 4 ? 10 : 9 + plan.floors.length * 5;
      lamps[i].distance = 22;
    });
    return;
  }
  for (const l of lamps) l.distance = 9;
  const at = mode === 'walk' ? me : { x: orbit.target.x / FT, z: orbit.target.z / FT };
  const rooms = plan.floors[level].rooms
    .filter((r) => !['stair', 'balcony', 'parking', 'store', 'dressing'].includes(r.type))
    .map((r) => ({ r, far: Math.hypot(r.x + r.w / 2 - at.x, r.y + r.d / 2 - at.z) }))
    .sort((a, b) => a.far - b.far);
  lamps.forEach((l, i) => {
    const r = rooms[i]?.r;
    l.intensity = r ? (night ? 7 : mode === 'walk' ? 1.6 : 0) : 0;
    if (r) l.position.set((r.x + r.w / 2) * FT, (level * STOREY + 8) * FT, (r.y + r.d / 2) * FT);
  });
}

// ---- Walking ----

const inside = (r, x, z) => x >= r.x && x <= r.x + r.w && z >= r.y && z <= r.y + r.d;

/** The height to stand at, or null if there is nothing to step on. */
function ground(x, z) {
  const options = [];
  if (stair && inside(stair.room, x, z)) {
    options.push(...stairHeights(stair.frame, x, z, plan.floors.length));
  } else if (inside({ ...plan.building, y: plan.building.y, d: plan.building.d }, x, z)) {
    plan.floors.forEach((_, i) => options.push(i * STOREY));
  } else if (plan.kind !== 'flat' && x > 0.5 && z > 0.5 && x < plan.plot.w - 0.5 && z < plan.plot.d - 0.5) {
    options.push(-0.45);
  }
  let best = null;
  for (const h of options) if (Math.abs(h - me.y) < 1.4 && (best === null || Math.abs(h - me.y) < Math.abs(best - me.y))) best = h;
  return best;
}

function blocked(x, z) {
  const at = Math.max(0, Math.min(plan.floors.length - 1, Math.round(me.y / STOREY)));
  const hit = ([x0, z0, x1, z1]) => {
    const dx = x - Math.max(x0, Math.min(x, x1)), dz = z - Math.max(z0, Math.min(z, z1));
    return dx * dx + dz * dz < RADIUS * RADIUS;
  };
  return house.floors[at].solids.some(hit) || (at === 0 && house.yard.some(hit));
}

function step(dx, dz) {
  // Try the whole move, then slide along whichever way is free.
  for (const [mx, mz] of [[dx, dz], [dx, 0], [0, dz]]) {
    if (!mx && !mz) continue;
    const x = me.x + mx, z = me.z + mz, h = ground(x, z);
    if (h === null || (blocked(x, z) && !blocked(me.x, me.z))) continue;
    me.x = x;
    me.z = z;
    me.y = h;
    return true;
  }
  return false;
}

/** Stands in the corner of a room with the widest view of it. */
function visit(floor, room) {
  level = floor;
  me.y = floor * STOREY;
  let best = null;
  const cx = room.x + room.w / 2, cz = room.y + room.d / 2;
  for (let i = 1; i < 12; i++) for (let j = 1; j < 12; j++) {
    const x = room.x + (room.w * i) / 12, z = room.y + (room.d * j) / 12;
    if (blocked(x, z) || ground(x, z) === null) continue;
    const far = Math.max(...[[0, 0], [1, 0], [0, 1], [1, 1]].map(([a, b]) => Math.hypot(room.x + a * room.w - x, room.y + b * room.d - z)));
    if (!best || far > best.far) best = { x, z, far };
  }
  if (!best) return false;
  Object.assign(me, { x: best.x, z: best.z, yaw: Math.atan2(best.x - cx, best.z - cz), pitch: Math.min(room.w, room.d) < 7.5 ? -0.32 : -0.12 });
  eye = me.y;
  return true;
}

const visitable = () => plan.floors.flatMap((f, i) => f.rooms.filter((r) => !['stair', 'passage', 'parking', 'store', 'dressing'].includes(r.type)).map((r) => [i, r]));

/** The tour stands in each room in turn and looks slowly around. */
let tour = null;
function playTour(on) {
  tour = on ? { list: visitable(), left: 0 } : null;
  $('tour').setAttribute('aria-pressed', !!tour);
  $('tour').lastElementChild.textContent = tour ? 'Stop tour' : 'Play tour';
  if (on) $('hint').hidden = $('rooms').hidden = true;
}

function guide(dt) {
  tour.left -= dt;
  if (tour.left > 0) {
    me.yaw += dt * 0.11 * tour.way;
    $('fade').style.opacity = tour.left < 0.35 ? 1 : 0;
    return;
  }
  for (let next; (next = tour.list.shift()); ) {
    if (!visit(...next)) continue;
    Object.assign(tour, { left: 6, way: tour.way === 1 ? -1 : 1 });
    me.yaw -= 0.33 * tour.way;
    return;
  }
  $('fade').style.opacity = 0;
  playTour(false);
}

function fillRooms() {
  const box = $('rooms');
  box.replaceChildren(...visitable().map(([i, r]) => {
    const b = document.createElement('button');
    b.textContent = plan.floors.length > 1 ? `${r.name}, ${i ? `floor ${i}` : 'ground'}` : r.name;
    b.onclick = () => {
      playTour(false);
      box.hidden = true;
      visit(i, r);
    };
    return b;
  }));
}

/** Small rooms need a wider view to be seen at all. */
function zoomFor() {
  const r = plan.floors[level].rooms.find((o) => inside(o, me.x, me.z)), want = r && Math.min(r.w, r.d) < 7.5 && r.type !== 'passage' ? 82 : camera.aspect < 0.75 ? 77 : 68;
  if (Math.abs(camera.fov - want) < 0.1) return;
  camera.fov += (want - camera.fov) * 0.12;
  camera.updateProjectionMatrix();
}

let eye = 0;
function walk(dt) {
  if (tour) guide(dt);
  let f = -push.y, s = push.x;
  if (keys.has('w') || keys.has('arrowup')) f += 1;
  if (keys.has('s') || keys.has('arrowdown')) f -= 1;
  if (keys.has('d')) s += 1;
  if (keys.has('a')) s -= 1;
  if (keys.has('arrowleft')) me.yaw += dt * 1.8;
  if (keys.has('arrowright')) me.yaw -= dt * 1.8;
  const n = Math.hypot(f, s);
  if (n > 0.05) {
    const k = (SPEED * dt * Math.min(1, n)) / n, sin = Math.sin(me.yaw), cos = Math.cos(me.yaw);
    step((-sin * f + cos * s) * k, (-cos * f - sin * s) * k);
  }
  eye += (me.y - eye) * Math.min(1, dt * 10);
  camera.position.set(me.x * FT, (eye + EYE) * FT, me.z * FT);
  camera.rotation.set(me.pitch, me.yaw, 0);
  zoomFor();
  const now = Math.max(0, Math.min(plan.floors.length - 1, Math.round(me.y / STOREY)));
  const room = plan.floors[now].rooms.find((r) => inside(r, me.x, me.z))?.name ?? 'Outside';
  if (now !== level || room !== here) {
    level = now;
    here = room;
    $('where').firstElementChild.textContent = room;
    markFloor();
    placeLamps();
    relight();
  }
}

function lookControls() {
  const el = renderer.domElement;
  let id = null, x = 0, y = 0;
  el.addEventListener('pointerdown', (e) => {
    if (mode !== 'walk' || id !== null) return;
    if (tour) playTour(false);
    $('fade').style.opacity = 0;
    $('rooms').hidden = true;
    id = e.pointerId;
    x = e.clientX;
    y = e.clientY;
    el.setPointerCapture(id);
    $('hint').hidden = true;
  });
  el.addEventListener('pointermove', (e) => {
    if (e.pointerId !== id) return;
    me.yaw += (e.clientX - x) * 0.0052;
    me.pitch = Math.max(-1.2, Math.min(1.2, me.pitch + (e.clientY - y) * 0.0042));
    x = e.clientX;
    y = e.clientY;
  });
  for (const t of ['pointerup', 'pointercancel']) el.addEventListener(t, (e) => e.pointerId === id && (id = null));
}

function stickControls() {
  const el = $('stick'), knob = el.firstElementChild;
  let id = null;
  const move = (e) => {
    const r = el.getBoundingClientRect(), max = 40;
    let x = e.clientX - r.left - r.width / 2, y = e.clientY - r.top - r.height / 2;
    const n = Math.hypot(x, y);
    if (n > max) (x *= max / n), (y *= max / n);
    push.x = x / max;
    push.y = y / max;
    knob.style.transform = `translate(${x}px,${y}px)`;
  };
  el.addEventListener('pointerdown', (e) => {
    if (tour) playTour(false);
    $('fade').style.opacity = 0;
    id = e.pointerId;
    el.setPointerCapture(id);
    move(e);
  });
  el.addEventListener('pointermove', (e) => e.pointerId === id && move(e));
  for (const t of ['pointerup', 'pointercancel']) {
    el.addEventListener(t, (e) => {
      if (e.pointerId !== id) return;
      id = null;
      push.x = push.y = 0;
      knob.style.transform = '';
    });
  }
}

function buttons() {
  const fill = (box, items, act) => {
    box.replaceChildren(...items.map(([v, label]) => {
      const b = document.createElement('button');
      b.dataset.v = v;
      b.textContent = label;
      b.onclick = () => act(v);
      return b;
    }));
  };
  fill($('modes'), [['outside', 'Outside'], ['dollhouse', 'Dollhouse'], ['walk', 'Walk inside']].filter(([v]) => v !== 'outside' || plan?.kind !== 'flat'), setMode);
  fill($('styles'), [['modern', 'Modern'], ['traditional', 'Indian classic'], ['minimal', 'Minimal'], ['luxury', 'Luxury']], (v) => {
    style = v;
    applyStyle(v).then(() => {
      if (style !== v) return;
      say('style', { style });
      show();
    });
  });
  fill($('floors'), (plan?.floors ?? []).map((_, i) => [i, i ? `F${i}` : 'G']), (v) => {
    if (mode === 'walk') {
      // Step out of the lift: stand in that floor's passage.
      const p = plan.floors[v].rooms.find((r) => r.type === 'passage');
      Object.assign(me, { x: p.x + p.w / 2, z: p.y + p.d / 2, y: v * STOREY });
      eye = me.y;
    } else {
      level = v;
      frame();
      show();
    }
  });
  if (plan) fillRooms();
  $('where').onclick = () => ($('rooms').hidden = !$('rooms').hidden);
  $('tour').onclick = () => {
    playTour(!tour);
    $('fade').style.opacity = 0;
  };
  $('night').onclick = () => {
    setLight(!night);
    show();
  };
}

function faceTrees() {
  for (const t of house.trees.children) t.rotation.y = Math.atan2(camera.position.x - t.position.x, camera.position.z - t.position.z);
}

function resize() {
  renderer.setSize(innerWidth, innerHeight);
  composer.setPixelRatio(renderer.getPixelRatio());
  composer.setSize(innerWidth, innerHeight);
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
  dirty = true;
}

// Slower phones trade sharpness, then soft shadows, for smooth walking.
let frames = 0, since = 0;
function pace(now) {
  if (now - since > 4000 && since) {
    const fps = (frames * 1000) / (now - since), ratio = renderer.getPixelRatio();
    if (fps < 24 && ratio > 1) {
      renderer.setPixelRatio(Math.max(1, ratio * 0.75));
      resize();
    } else if (fps < 20 && ao.configuration.aoSamples > 8) {
      ao.setQualityMode('Performance');
    }
    say('pace', { fps: Math.round(fps), ratio });
  }
  if (!since || now - since > 4000) [frames, since] = [0, now];
  frames++;
}

let before = 0;
function tick(now) {
  requestAnimationFrame(tick);
  const dt = Math.min(0.05, (now - before) / 1000);
  before = now;
  if (!plan) return;
  if (mode === 'walk') walk(dt);
  else orbit.update();
  if (mode === 'walk' || dirty) {
    dirty = false; // a still dollhouse costs no battery
    faceTrees();
    composer.render();
    if (mode === 'walk') pace(now);
  }
}

window.loadPlan = async (next) => {
  try {
    await load(next);
  } catch (e) {
    fail('This design could not be shown in 3D.');
    say('crash', { message: String(e?.stack ?? e) });
    console.error(e);
  }
};
/** Sends a picture of the current view to the app. */
window.takePhoto = () => {
  faceTrees();
  composer.render();
  say('photo', { data: renderer.domElement.toDataURL('image/jpeg', 0.92) });
};
window.engineState = () => ({ mode, level, me: { ...me }, here, draws: renderer.info.render.calls, triangles: renderer.info.render.triangles });
window.engineStep = (dx, dz) => step(dx, dz); // used by automated checks

try {
  start();
  say('loaded');
} catch (e) {
  fail('This phone cannot show 3D graphics. The 2D plan still works.');
}
