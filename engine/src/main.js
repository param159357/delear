import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { SMAAPass } from 'three/addons/postprocessing/SMAAPass.js';
import { N8AOPass } from 'n8ao';
import { loadSky } from './packs.js';
import { addPhoto } from './surfaces.js';
import { createMaterials } from './materials.js';
import { buildAround, buildHouse, buildModel, buildShell, entrance, placeItems, stairFrame, stairHeights, tallness, FT, STOREY } from './house.js';
import { prepareSurfaces } from './surfaces.js';

const $ = (id) => document.getElementById(id);
const EYE = 5.4, RADIUS = 0.62, SPEED = 5.5; // feet, feet per second
const say = (type, data = {}) => window.Delear?.postMessage(JSON.stringify({ type, ...data }));

let renderer, scene, camera, orbit, sun, materials, applyStyle, plan, house, stair, dome, skyMat, plainMat, mark;
let composer, ao, pmrem, skyLight, outdoors, probeCam, ticket = 0;
const probes = new Map(); // captured light, by room
let mode = 'dollhouse', level = 0, night = false, style = 'modern', dirty = true, editing = false, chosen = null;
let here = '', roomNow = null;
const lamps = [];
const me = { x: 0, y: 0, z: 0, yaw: 0, pitch: 0 }; // feet
const push = { x: 0, y: 0 }, keys = new Set();

// Moving pictures are drawn plainly and fast. Once the view rests, one fine
// picture with soft contact shadows replaces them.
const FINE = Math.min(devicePixelRatio, 2);
let quick = Math.min(FINE, 1.5), fineOk = true, fineDone = false, moved = 0;

function start() {
  renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(quick);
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
  sun.shadow.mapSize.setScalar(2048);
  sun.shadow.bias = -0.0004;
  sun.shadow.normalBias = 0.03;
  sun.shadow.radius = 2;
  scene.add(sun, sun.target);
  for (let i = 0; i < 3; i++) {
    const l = new THREE.PointLight('#fff3e4', 0, 9, 1.8);
    lamps.push(l);
    scene.add(l);
  }
  // The sky is a dome of our own, so that both ways of drawing treat it alike.
  skyMat = new THREE.MeshBasicMaterial({ side: THREE.BackSide, fog: false, depthWrite: false });
  plainMat = skyMat.clone();
  dome = new THREE.Mesh(new THREE.SphereGeometry(380, 48, 24).scale(-1, 1, 1), plainMat);
  skyMat.side = plainMat.side = THREE.FrontSide;
  dome.renderOrder = -1;
  dome.frustumCulled = false;
  dome.onBeforeRender = (_, __, cam) => {
    dome.matrixWorld.makeTranslation(new THREE.Vector3().setFromMatrixPosition(cam.matrixWorld));
    dome.modelViewMatrix.multiplyMatrices(cam.matrixWorldInverse, dome.matrixWorld);
  };
  scene.add(dome);
  const target = new THREE.WebGLCubeRenderTarget(64, { type: THREE.HalfFloatType, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter });
  probeCam = new THREE.CubeCamera(0.1, 390, target);
  scene.add(probeCam);

  composer = new EffectComposer(renderer, new THREE.WebGLRenderTarget(1, 1, { type: THREE.HalfFloatType }));
  ao = new N8AOPass(scene, camera, 1, 1);
  Object.assign(ao.configuration, { aoRadius: 0.7, distanceFalloff: 0.6, intensity: 2.2, halfRes: true, depthAwareUpsampling: true, gammaCorrection: false, color: new THREE.Color('#14110e') });
  ao.setQualityMode('Medium');
  composer.addPass(ao);
  composer.addPass(new OutputPass());
  composer.addPass(new SMAAPass());

  mark = new THREE.Group();
  mark.add(
    new THREE.LineSegments(new THREE.EdgesGeometry(new THREE.BoxGeometry(1, 1, 1)), new THREE.LineBasicMaterial({ color: '#ffb000', depthTest: false, transparent: true, toneMapped: false })),
    new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), new THREE.MeshBasicMaterial({ color: '#ffb000', transparent: true, opacity: 0.16, depthWrite: false, toneMapped: false })),
  );
  mark.visible = false;
  mark.children[0].renderOrder = 9;
  scene.add(mark);

  editControls(); // first, so that it can take a drag away from the others
  orbit = new OrbitControls(camera, renderer.domElement);
  orbit.addEventListener('start', () => (held = true));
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

async function prepare(name) {
  const sky = await loadSky();
  skyLight = sky;
  sky.view.mapping = THREE.UVMapping;
  sky.view.offset.x = 0.5;
  if (!skyMat.map) (skyMat.map = sky.view), (skyMat.needsUpdate = true);
  outdoors ??= pmrem.fromEquirectangular(sky.light).texture;
  await applyStyle(name);
}

async function load(next) {
  const mine = ++ticket;
  await prepare(next.style);
  const built = await buildHouse(next, materials);
  if (mine !== ticket) return; // a newer design was asked for
  if (house) {
    scene.remove(house.root);
    house.root.traverse((o) => o.isInstancedMesh && o.dispose());
  }
  plan = next;
  level = 0; // the last home may have had more floors
  style = plan.style;
  house = built;
  clearProbes();
  scene.add(house.root);
  settle();
  buttons();
  setLight(false);
  setMode('dollhouse');
  $('note').hidden = true;
  say('ready');
}

/** Sets the stairs and the sun up for the current plan. */
function settle() {
  const s = plan.floors[0].rooms.find((r) => r.type === 'stair');
  stair = s && { room: s, frame: stairFrame(plan.floors[0], s) };
  const size = Math.hypot(plan.building.w, plan.building.d) * FT, reach = size * 0.62 + 2.5;
  // The sun stands where it would mid-morning, given which way the home faces.
  const bearing = ((130 - plan.facing - 180) * Math.PI) / 180;
  const dir = new THREE.Vector3(Math.sin(bearing), 0.85, -Math.cos(bearing)).normalize();
  sun.target.position.set((plan.building.x + plan.building.w / 2) * FT, 0, (plan.building.y + plan.building.d / 2) * FT);
  sun.position.copy(sun.target.position).addScaledVector(dir, 60);
  Object.assign(sun.shadow.camera, { left: -reach, right: reach, top: reach, bottom: -reach, near: 5, far: 120 });
  sun.shadow.camera.updateProjectionMatrix();
}

/** Swaps in a changed plan, rebuilding only what differs. The view stays put. */
let changing = Promise.resolve();
async function update(next) {
  if (!house) return load(next);
  await prepareSurfaces(next, materials);
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b), old = plan;
  if (old.floors.length !== next.floors.length || old.kind !== next.kind) {
    const keep = { mode, level: Math.min(level, next.floors.length - 1) };
    await load(next);
    if (keep.mode !== 'dollhouse') setMode(keep.mode);
    else (level = keep.level), frame(), show();
    return;
  }
  const outer = !same(old.building, next.building) || !same(old.plot, next.plot);
  let shell = outer;
  for (let i = 0; i < next.floors.length; i++) {
    const a = old.floors[i], b = next.floors[i], walls = outer || !same(a.rooms, b.rooms) || !same(a.walls, b.walls);
    if (walls) await buildShell(house, next, i);
    if (walls || !same(a.furniture, b.furniture)) await placeItems(house, next, i);
    if (walls || !same(a.furniture, b.furniture)) for (const [k, t] of probes) if (k.startsWith(`${i}/`)) t.dispose(), probes.delete(k);
    shell ||= walls;
    // A piece dropped where it cannot stand goes back.
    house.floors[i].items.forEach((g, n) => g.position.set(next.floors[i].furniture[n].x * FT, g.position.y, next.floors[i].furniture[n].y * FT));
  }
  if (shell) await buildAround(house, next);
  plan = next;
  jobs.length = 0;
  settle();
  if (shell) fillRooms();
  here = '';
  show();
}

function setMode(next) {
  mode = next;
  playTour(false);
  $('fade').style.opacity = 0;
  here = '';
  if (mode === 'walk') {
    level = 0;
    const e = entrance(plan);
    Object.assign(me, e
      ? { x: e.x + e.dx * 3, z: e.z + e.dz * 3, yaw: Math.atan2(-e.dx, -e.dz) }
      : { x: plan.building.x + plan.building.w / 2, z: plan.building.y + plan.building.d - 5, yaw: 0 }, { y: 0, pitch: -0.05 });
    // Begin with the best view of the room behind the front door.
    const first = plan.floors[0].rooms.find((r) => inside(r, me.x, me.z));
    if (first) visit(0, first);
    else if (visitable().length) visit(...visitable()[0]);
  } else {
    if (mode === 'outside') level = plan.floors.length - 1;
    frame();
  }
  orbit.enabled = mode !== 'walk';
  camera.fov = mode === 'walk' ? 68 : 45;
  camera.updateProjectionMatrix();
  show();
}

let held = false;
function frame() {
  held = false;
  const b = plan.building, inside = mode === 'dollhouse';
  if (inside) {
    camera.fov = 45;
    camera.updateProjectionMatrix();
    const rooms = plan.floors[level].rooms, y = level * STOREY * FT;
    const lo = (k) => Math.min(...rooms.map((r) => r[k])) * FT, hi = (k, w) => Math.max(...rooms.map((r) => r[k] + r[w])) * FT;
    const room = rooms.length ? [lo('x'), hi('x', 'w'), y, y + 5 * FT, lo('y'), hi('y', 'd')] : [b.x * FT, (b.x + b.w) * FT, y, y + 1, b.y * FT, (b.y + b.d) * FT];
    orbit.maxDistance = 200;
    orbit.target.copy(fit(room, new THREE.Vector3(0.16, 1.2, 0.72).normalize(), 0.9));
    orbit.minDistance = 2;
    orbit.maxDistance = camera.position.distanceTo(orbit.target) * 1.8;
    orbit.update();
    return;
  }
  const h = plan.floors.length * STOREY * 0.45 * FT;
  orbit.target.set((b.x + b.w / 2) * FT, h, (b.y + b.d / 2) * FT);
  // Fit the building across the narrower side of the screen.
  const size = Math.hypot(b.w, b.d) * FT, wide = Math.min(1, camera.aspect * 0.98);
  const dist = (size * 1.55 + plan.floors.length) / wide;
  const v = new THREE.Vector3(0.6, 0.2, 1);
  camera.position.copy(orbit.target).addScaledVector(v.normalize(), dist);
  orbit.minDistance = 2;
  orbit.maxDistance = dist * 2;
  orbit.update();
}

function show() {
  const walk = mode === 'walk', outside = mode === 'outside';
  house.floors.forEach((f, i) => {
    const cut = mode === 'dollhouse' && i === level;
    f.low.visible = cut;
    f.body.visible = !cut && (walk || outside || i < level);
    f.ceiling.visible = walk || outside || i < level;
  });
  house.roof.visible = walk || outside;
  // A flat's lobby and the garden below it are only there to be seen from inside.
  house.site.visible = walk || plan.kind !== 'flat';
  const away = outside ? camera.position.distanceTo(orbit.target) : 0; // tall screens stand further back
  dome.material = !night && (walk || outside) ? skyMat : plainMat;
  plainMat.color.set(night ? (outside ? '#26344f' : '#0d131d') : '#f2f5f6');
  skyMat.color.setScalar(walk ? 0.9 : 1.9);
  scene.fog = walk || outside ? new THREE.Fog(night ? (outside ? '#26344f' : '#0d131d') : walk ? '#c9d6de' : '#b9c4d2', 50 + away, 170 + away) : null;
  scene.traverse((o) => {
    if (o.userData.styles) o.visible = o.userData.styles.includes(style);
  });
  shade();
  relight();
  $('stick').hidden = $('where').hidden = !walk;
  $('tour').hidden = !walk || editing;
  $('rooms').hidden = true;
  $('hint').hidden = !walk || editing;
  $('styles').hidden = walk || editing;
  $('floors').hidden = plan.floors.length < 2 || outside;
  for (const el of $('modes').children) el.setAttribute('aria-pressed', el.dataset.v === mode);
  for (const el of $('styles').children) el.setAttribute('aria-pressed', el.dataset.v === style);
  markFloor();
  placeLamps();
  redraw();
}

/** Shadows are drawn once with everything in place, then kept. */
let speck;
function shade() {
  house.floors.forEach((f, i) => f.items.forEach((g) => {
    g.visible = mode !== 'dollhouse' || i <= level;
    for (const m of g.children) if (m.userData.high) m.visible = mode !== 'dollhouse' || i < level;
  }));
  speck ??= new THREE.WebGLRenderTarget(1, 1);
  renderer.shadowMap.needsUpdate = true;
  const old = scene.environment;
  scene.environment = outdoors;
  renderer.setRenderTarget(speck);
  renderer.render(scene, camera);
  renderer.setRenderTarget(null);
  scene.environment = old;
  reveal();
}

const OPEN = (r) => !r || ['balcony', 'parking', 'sitout'].includes(r.type);

/** Leaves out furniture in rooms that cannot be seen from [room]. */
function reveal(at = level, room = roomNow) {
  if (mode === 'outside') {
    // From the street, only the front rooms show anything through their windows.
    for (const f of house.floors) {
      const front = Math.max(...f.rooms.map((r) => r.y + r.d)) - 5;
      for (const g of f.items) g.visible = f.rooms.some((r) => r.id === g.userData.room && (OPEN(r) || r.y + r.d > front));
    }
    return;
  }
  if (mode !== 'walk') return;
  const f = house.floors[at], far = new Map();
  if (room && f.links.has(room.id)) {
    const queue = [[room.id, 0]];
    while (queue.length) {
      const [id, d] = queue.shift();
      if (far.has(id) && far.get(id) <= d) continue;
      far.set(id, d);
      for (const [o, cost] of f.links.get(id) ?? []) if (d + cost <= 2) queue.push([o, d + cost]);
    }
  }
  const all = OPEN(room), byStairs = all || [...far].some(([id, d]) => d === 0 && f.rooms.find((r) => r.id === id)?.type === 'stair');
  house.floors.forEach((o, i) => {
    o.ceiling.visible = Math.abs(i - at) <= (byStairs ? 9 : 0);
    for (const g of o.items) g.visible = i === at ? all || !g.userData.room || far.has(g.userData.room) : all && Math.abs(i - at) < 2;
  });
  house.roof.visible = all;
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
}

function clearProbes() {
  for (const t of probes.values()) t.dispose();
  probes.clear();
  jobs.length = 0;
}

/** Uses open-air light outside, and light captured in the current room inside. */
function relight() {
  if (mode !== 'walk' || !here) {
    scene.environment = outdoors;
    scene.environmentIntensity = night ? (mode === 'outside' ? 0.1 : 0.05) : mode === 'outside' ? 1.05 : 0.85;
    renderer.toneMappingExposure = night ? 1.2 : mode === 'outside' ? 0.92 : 0.85;
    return;
  }
  const open = OPEN(roomNow);
  renderer.toneMappingExposure = night ? 1.35 : open ? 0.72 : 2.6;
  if (open) {
    scene.environment = outdoors;
    scene.environmentIntensity = night ? 0.05 : 0.75;
    return;
  }
  const key = probeKey(level, roomNow);
  if (!probes.has(key)) {
    // Light from next door serves until this room's own is ready.
    const near = [...probes].filter(([k]) => k.startsWith(`${level}/`) && k.endsWith(`/${night}/${style}`)).at(-1);
    ask(level, roomNow, true);
    if (!near) while (jobs.length) work();
    else {
      scene.environment = near[1].texture;
      scene.environmentIntensity = 1;
      return;
    }
  }
  scene.environment = probes.get(key).texture;
  scene.environmentIntensity = 1;
  // Get the rooms next door ready while the visitor stands still.
  for (const [id] of house.floors[level].links.get(roomNow.id) ?? []) {
    const r = plan.floors[level].rooms.find((o) => o.id === id);
    if (r && !OPEN(r)) ask(level, r);
  }
}

const probeKey = (at, room) => `${at}/${room.id}/${night}/${style}`;
const jobs = [];
function ask(at, room, urgent = false) {
  const key = probeKey(at, room), old = jobs.findIndex((j) => j.key === key);
  if (probes.has(key) || (old >= 0 && !urgent)) return;
  const job = old >= 0 ? jobs.splice(old, 1)[0] : { key, at, room, face: 0, round: 0, light: null };
  job.urgent = urgent;
  urgent ? jobs.unshift(job) : jobs.push(job);
}

/**
 * Photographs a room from its centre, one side at a time, and uses the picture
 * as its light. A second round adds the light that bounces off the walls.
 */
function work() {
  const j = jobs[0], { room } = j, rounds = 2;
  const old = [scene.fog, renderer.toneMapping, scene.environment, scene.environmentIntensity, skyMat.color.r, mark.visible];
  scene.fog = null;
  mark.visible = false;
  renderer.toneMapping = THREE.NoToneMapping;
  skyMat.color.setScalar(5); // the real sky is far brighter than a photo of it
  scene.environment = j.light?.texture ?? outdoors;
  scene.environmentIntensity = j.light ? 1.2 : night ? 0.03 : 0.3;
  probeCam.position.set((room.x + room.w / 2) * FT, (j.at * STOREY + 5) * FT, (room.y + room.d / 2) * FT);
  if (probeCam.coordinateSystem !== renderer.coordinateSystem) {
    probeCam.coordinateSystem = renderer.coordinateSystem;
    probeCam.updateCoordinateSystem();
  }
  probeCam.updateMatrixWorld(true);
  reveal(j.at, room);
  const target = probeCam.renderTarget;
  target.texture.generateMipmaps = j.face === 5;
  renderer.setRenderTarget(target, j.face);
  renderer.render(scene, probeCam.children[j.face]);
  renderer.setRenderTarget(null);
  if (++j.face === 6) {
    const next = pmrem.fromCubemap(target.texture);
    j.light?.dispose();
    j.light = next;
    j.face = 0;
    if (++j.round === rounds) {
      jobs.shift();
      probes.set(j.key, next);
    }
  }
  [scene.fog, renderer.toneMapping, scene.environment, scene.environmentIntensity] = old;
  skyMat.color.setScalar(old[4]);
  mark.visible = old[5];
  reveal();
  if (!j.face && j.round === rounds && roomNow && j.key === probeKey(level, roomNow)) {
    relight();
    redraw();
  }
}

/** The nearest rooms get real lights; more would slow a phone down. */
function placeLamps() {
  if (mode === 'outside' && night) {
    // Garden lights wash the front and the side that faces the viewer.
    const b = plan.building, high = plan.floors.length * STOREY * 0.55 * FT, front = b.y + b.d;
    [[b.x + b.w * 0.25, front + 7], [b.x + b.w * 0.8, front + 7], [b.x + b.w + 7, b.y + b.d * 0.5]].forEach(([x, z], i) => {
      lamps[i].position.set(x * FT, high, z * FT);
      lamps[i].intensity = 12 + plan.floors.length * 6;
      lamps[i].distance = 24;
    });
    return;
  }
  for (const l of lamps) l.distance = 9;
  const at = mode === 'walk' ? me : { x: orbit.target.x / FT, z: orbit.target.z / FT };
  const rooms = plan.floors[level].rooms
    .filter((r) => !['stair', 'balcony', 'parking', 'sitout', 'store', 'dressing', 'utility'].includes(r.type))
    .map((r) => ({ r, far: Math.hypot(Math.max(0, r.x - at.x, at.x - r.x - r.w), Math.max(0, r.y - at.z, at.z - r.y - r.d)) }))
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
  if (stair && plan.floors.length > 1 && inside(stair.room, x, z)) {
    options.push(...stairHeights(stair.frame, x, z, plan.floors.length));
  } else {
    plan.floors.forEach((f, i) => f.rooms.some((r) => inside(r, x, z)) && options.push(i * STOREY));
    if (plan.kind !== 'flat' && x > 0.5 && z > 0.5 && x < plan.plot.w - 0.5 && z < plan.plot.d - 0.5) options.push(-0.45);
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

let eye = 0, pose = '';
/** Whether the visitor stands exactly as when the last picture was drawn. */
function turned() {
  const next = `${me.x},${me.z},${me.yaw},${me.pitch}`, same = next === pose;
  pose = next;
  return same;
}

function walk(dt) {
  if (tour) guide(dt);
  let f = -push.y, s = push.x;
  if (keys.has('w') || keys.has('arrowup')) f += 1;
  if (keys.has('s') || keys.has('arrowdown')) f -= 1;
  if (keys.has('d')) s += 1;
  if (keys.has('a')) s -= 1;
  if (keys.has('arrowleft')) me.yaw += dt * 1.8;
  if (keys.has('arrowright')) me.yaw -= dt * 1.8;
  const n = Math.hypot(f, s), wasEye = eye, wasFov = camera.fov;
  if (n > 0.05) {
    const k = (SPEED * dt * Math.min(1, n)) / n, sin = Math.sin(me.yaw), cos = Math.cos(me.yaw);
    step((-sin * f + cos * s) * k, (-cos * f - sin * s) * k);
  }
  eye += (me.y - eye) * Math.min(1, dt * 10);
  if (Math.abs(me.y - eye) < 0.003) eye = me.y;
  camera.position.set(me.x * FT, (eye + EYE) * FT, me.z * FT);
  camera.rotation.set(me.pitch, me.yaw, 0);
  zoomFor();
  const now = Math.max(0, Math.min(plan.floors.length - 1, Math.round(me.y / STOREY)));
  const room = plan.floors[now].rooms.find((r) => inside(r, me.x, me.z));
  if (now !== level || !here || room?.id !== roomNow?.id) {
    level = now;
    roomNow = room ?? null;
    here = room?.name ?? 'Outside';
    $('where').firstElementChild.textContent = here;
    markFloor();
    placeLamps();
    reveal();
    relight();
    dirty = true;
  }
  if (!turned() || wasEye !== eye || wasFov !== camera.fov) dirty = true;
}

function lookControls() {
  const el = renderer.domElement;
  let id = null, x = 0, y = 0;
  el.addEventListener('pointerdown', (e) => {
    if (mode !== 'walk' || id !== null || drag) return;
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
      // Step out of the lift into the first room people gather in.
      const f = plan.floors[v].rooms, p = ['living', 'lounge', 'dining', 'passage', 'bedroom'].map((t) => f.find((r) => r.type === t)).find(Boolean) ?? f[0];
      if (p) visit(v, p);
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

function resize() {
  renderer.setSize(innerWidth, innerHeight);
  composer.setPixelRatio(FINE);
  composer.setSize(innerWidth, innerHeight);
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
  // The home fills the new space, unless the owner chose a view of their own.
  if (plan && mode === 'dollhouse' && !held) frame();
  redraw();
}

function redraw() {
  dirty = true;
  fineDone = false;
  moved = performance.now();
}

function sharp(ratio) {
  if (renderer.getPixelRatio() !== ratio) renderer.setPixelRatio(ratio);
}

function draw(fine) {
  if (fine) {
    sharp(FINE);
    composer.render();
  } else {
    sharp(quick);
    renderer.render(scene, camera);
  }
}

// Sharpness follows what the phone can keep up with while things move.
let run = [], told = 0;
function pace(gap, now) {
  if (gap > 250) return void (run = []);
  run.push(gap);
  if (run.length < 24) return;
  const ms = run.sort((a, b) => a - b)[12];
  run = [];
  if (ms > 30 && quick > 0.7) quick = Math.max(0.7, quick * (ms > 55 ? 0.7 : 0.85));
  else if (ms < 17.5 && quick < Math.min(FINE, 1.5) && now - told > 6000) quick = Math.min(FINE, 1.5, quick * 1.1);
  else if (now - told < 4000) return;
  told = now;
  say('pace', { fps: Math.round(1000 / ms), ratio: +quick.toFixed(2) });
}

let before = 0, flowing = false;
function tick(now) {
  requestAnimationFrame(tick);
  const gap = now - before, dt = Math.min(0.05, gap / 1000);
  before = now;
  if (!plan) return;
  if (mode === 'walk') walk(dt);
  else orbit.update();
  // One side of a neighbouring room at a time, so nobody notices.
  if (jobs.length && (jobs[0].urgent || (!dirty && now - moved > 120))) work();
  if (dirty) {
    dirty = false; // a still view costs no battery
    fineDone = false;
    moved = now;
    draw(false);
    if (flowing) pace(gap, now);
    flowing = true;
    return;
  }
  flowing = false;
  if (!fineDone && !jobs.length && fineOk && now - moved > 260 && !tour && !drag) {
    fineDone = true;
    const t = performance.now(), gl = renderer.getContext();
    draw(true);
    if (!timed) {
      // Very slow phones do without the fine picture.
      gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4));
      if (warm++) (timed = true), (fineOk = performance.now() - t < 900);
    }
  }
}
let timed = false, warm = 0;

// ---- Changing things by touch ----

const ray = new THREE.Raycaster(), box = new THREE.Box3();

/** What a finger points at: a piece of furniture, or a spot on the house. */
function aim(e) {
  const p = new THREE.Vector2((e.clientX / innerWidth) * 2 - 1, 1 - (e.clientY / innerHeight) * 2);
  camera.updateMatrixWorld();
  ray.setFromCamera(p, camera);
  let best = null;
  const shells = house.floors.flatMap((f, i) => [[f.body, i], [f.low, i]]).filter(([g]) => g.visible);
  for (const [g, i] of shells) {
    for (const h of ray.intersectObject(g, true)) {
      if (!h.object.visible || (best && h.distance >= best.far)) continue;
      const n = h.face.normal;
      best = { far: h.distance, level: i, point: h.point, n: [n.x, n.y, n.z], mat: h.object.userData.mat ?? '', item: null };
    }
  }
  const local = new THREE.Ray(), inv = new THREE.Matrix4(), at = new THREE.Vector3();
  house.floors.forEach((f, i) => {
    if (mode === 'dollhouse' && i !== level) return;
    f.items.forEach((g, n) => {
      if (!g.visible) return;
      const o = plan.floors[i].furniture[n];
      box.min.set((-o.w / 2) * FT, 0, (-o.d / 2) * FT);
      box.max.set((o.w / 2) * FT, tallness(o) * FT, (o.d / 2) * FT);
      g.updateMatrixWorld();
      local.copy(ray.ray).applyMatrix4(inv.copy(g.matrixWorld).invert());
      if (!local.intersectBox(box, at)) return;
      const point = at.clone().applyMatrix4(g.matrixWorld), far = point.distanceTo(ray.ray.origin);
      if (!best || far < best.far + 0.02) best = { far, level: i, point, n: [0, 1, 0], mat: '', item: n };
    });
  });
  return best;
}

let drag = null;
function editControls() {
  const el = renderer.domElement;
  let tap = null;
  el.addEventListener('pointerdown', (e) => {
    if (!editing || !plan || drag) return;
    tap = { id: e.pointerId, x: e.clientX, y: e.clientY, t: e.timeStamp };
    if (chosen?.item == null) return;
    const hit = aim(e);
    if (hit?.item !== chosen.item || hit.level !== chosen.level) return;
    // The chosen piece slides over the floor under the finger.
    const g = house.floors[hit.level].items[hit.item];
    drag = { id: e.pointerId, g, hit, start: g.position.clone(), plane: new THREE.Plane(new THREE.Vector3(0, 1, 0), -hit.point.y), moved: false };
    orbit.enabled = false;
    el.setPointerCapture(e.pointerId);
  }, true);
  el.addEventListener('pointermove', (e) => {
    if (tap?.id === e.pointerId && Math.hypot(e.clientX - tap.x, e.clientY - tap.y) > 9) tap = null;
    if (drag?.id !== e.pointerId || tap) return;
    ray.setFromCamera(new THREE.Vector2((e.clientX / innerWidth) * 2 - 1, 1 - (e.clientY / innerHeight) * 2), camera);
    const p = ray.ray.intersectPlane(drag.plane, new THREE.Vector3());
    if (!p || p.distanceTo(camera.position) > 60) return;
    drag.moved = true;
    drag.g.position.set(drag.start.x + p.x - drag.hit.point.x, drag.start.y, drag.start.z + p.z - drag.hit.point.z);
    mark.position.x = drag.g.position.x;
    mark.position.z = drag.g.position.z;
    dirty = true;
  }, true);
  const end = (e) => {
    if (drag?.id === e.pointerId) {
      const { g, hit, moved: slid, start } = drag;
      drag = null;
      orbit.enabled = mode !== 'walk';
      if (slid && e.type === 'pointerup') {
        say('move', { level: hit.level, item: hit.item, x: g.position.x / FT, y: g.position.z / FT });
        redraw();
        tap = null;
        return;
      }
      g.position.copy(start);
    }
    if (tap?.id === e.pointerId && e.type === 'pointerup' && e.timeStamp - tap.t < 600) {
      const h = aim(e);
      say('pick', h ? { level: h.level, item: h.item, x: h.point.x / FT, y: h.point.z / FT, h: h.point.y / FT - h.level * STOREY, n: h.n, mat: h.mat } : { level, item: null, none: true });
    }
    tap = null;
  };
  for (const t of ['pointerup', 'pointercancel']) el.addEventListener(t, end, true);
}

/** Outlines a chosen thing: { level, x, y, w, d, from, to, item } in feet, or null. */
const inTurn = (work) => (changing = changing.then(work).catch((e) => {
  say('crash', { message: String(e?.stack ?? e) });
  console.error(e);
}));
function select(s) {
  chosen = s;
  mark.visible = !!s;
  if (s) {
    const grow = 0.08, h = s.item != null ? tallness(plan.floors[s.level].furniture[s.item] ?? {}) : s.to - s.from;
    mark.position.set(s.x * FT, (s.level * STOREY + (s.from ?? 0) + h / 2) * FT, s.y * FT);
    mark.scale.set((s.w + grow) * FT, (h + grow) * FT, (s.d + grow) * FT);
  }
  if (plan) redraw();
}
// Changes happen one after the other, in the order the app sent them.
window.selectBox = (s) => inTurn(() => select(s));
window.setEdit = (on) => {
  editing = on;
  if (!on) select(null);
  if (tour) playTour(false);
  if (plan) show();
};
/** Tiles, paint swatches and pieces from the owner's camera. */
window.addPhoto = (id, url) => inTurn(() => addPhoto(id, url));
window.updatePlan = (next) => inTurn(() => update(next));
/** Turns the walk to a room, or shows a floor. */
window.goTo = (at, id) => {
  const r = plan.floors[at]?.rooms.find((o) => o.id === id);
  if (mode === 'walk' && r) visit(at, r);
  else if (mode === 'dollhouse' && at !== level) (level = at), frame(), show();
};

/** Pictures of single floors with their walls cut low, for the design list. */
window.snapPlans = (list) => inTurn(() => snap(list));
async function snap(list) {
  document.body.classList.add('snap');
  for (const { id, plan: p, level: at, w, h } of list) {
    try {
      await prepare(p.style);
      const model = await buildModel(p, at, materials);
      scene.add(model.root);
      const labels = portrait(p, at, w / h, model);
      renderer.setPixelRatio(1);
      renderer.setSize(w, h, false);
      renderer.shadowMap.needsUpdate = true;
      composer.setPixelRatio(1);
      composer.setSize(w, h);
      composer.render();
      say('snap', { id, level: at, data: renderer.domElement.toDataURL('image/webp', 0.86), labels });
      scene.remove(model.root);
    } catch (e) {
      say('snap', { id, level: at, error: String(e?.stack ?? e) });
      console.error(e);
    }
  }
  say('snapped');
}

/** Moves the camera back along [look] until the whole block fills [share] of the picture. Returns what it looks at. */
function fit([x0, x1, y0, y1, z0, z1], look, share) {
  const corners = [x0, x1].flatMap((x) => [z0, z1].flatMap((z) => [y0, y1].map((h) => new THREE.Vector3(x, h, z))));
  const at = new THREE.Vector3((x0 + x1) / 2, y0, (z0 + z1) / 2), side = new THREE.Vector3(0, 1, 0).cross(look).normalize(), up = look.clone().cross(side);
  // Sliding over the floor instead of straight up keeps the target on it.
  const over = up.clone().setY(0).normalize(), steep = 1 / Math.max(0.3, over.dot(up));
  let dist = Math.hypot(x1 - x0, z1 - z0) * 3;
  const look0 = () => {
    camera.position.copy(at).addScaledVector(look, dist);
    camera.lookAt(at);
    camera.updateMatrixWorld();
  };
  for (let i = 0; i < 9; i++) {
    look0();
    const s = corners.map((c) => c.clone().project(camera)), xs = s.map((c) => c.x), ys = s.map((c) => c.y);
    const half = Math.tan((camera.fov * Math.PI) / 360) * dist, dx = (Math.min(...xs) + Math.max(...xs)) / 2, dy = (Math.min(...ys) + Math.max(...ys)) / 2;
    at.addScaledVector(side, dx * half * camera.aspect).addScaledVector(over, dy * half * steep);
    dist *= Math.max(Math.max(...xs) - Math.min(...xs), Math.max(...ys) - Math.min(...ys)) / 2 / share;
  }
  look0();
  return at;
}

function portrait(p, at, aspect, model) {
  const rooms = p.floors[at].rooms, y = at * STOREY * FT;
  const x0 = Math.min(...rooms.map((r) => r.x)) * FT, x1 = Math.max(...rooms.map((r) => r.x + r.w)) * FT;
  const z0 = Math.min(...rooms.map((r) => r.y)) * FT, z1 = Math.max(...rooms.map((r) => r.y + r.d)) * FT;
  scene.traverse((o) => {
    if (o.userData.styles) o.visible = o.userData.styles.includes(p.style);
    if (o.userData.high) o.visible = false;
  });
  dome.material = plainMat;
  plainMat.color.set('#ffffff').multiplyScalar(4);
  scene.fog = null;
  scene.environment = outdoors;
  scene.environmentIntensity = 0.85;
  renderer.toneMappingExposure = 1.12;
  materials.lamp.emissiveIntensity = 1.5;
  for (const l of lamps) l.intensity = 0;
  sun.intensity = 4.4;
  // Light always falls from the upper left, as in a printed drawing.
  const mid = new THREE.Vector3((x0 + x1) / 2, y, (z0 + z1) / 2), reach = Math.hypot(x1 - x0, z1 - z0) * 0.62 + 1;
  sun.target.position.copy(mid);
  sun.position.copy(mid).add(new THREE.Vector3(-0.55, 1.3, -0.45).normalize().multiplyScalar(60));
  Object.assign(sun.shadow.camera, { left: -reach, right: reach, top: reach, bottom: -reach, near: 5, far: 120 });
  sun.shadow.camera.updateProjectionMatrix();
  camera.aspect = aspect;
  camera.fov = 24;
  camera.updateProjectionMatrix();
  fit([x0, x1, y - 0.15, y + 5 * FT, z0, z1], new THREE.Vector3(0, 1.25, 0.72).normalize(), 0.95);
  const spot = (x, z) => {
    const v = new THREE.Vector3(x * FT, y + 0.1, z * FT).project(camera);
    return [+((v.x + 1) / 2).toFixed(4), +((1 - v.y) / 2).toFixed(4)];
  };
  return rooms.map((r) => ({ id: r.id, at: spot(r.x + r.w / 2, r.y + r.d / 2), left: spot(r.x, r.y + r.d / 2)[0], right: spot(r.x + r.w, r.y + r.d / 2)[0], top: spot(r.x + r.w / 2, r.y)[1], bottom: spot(r.x + r.w / 2, r.y + r.d)[1] }));
}

window.loadPlan = async (next) => {
  try {
    await changing;
    await load(next);
  } catch (e) {
    fail('This design could not be shown in 3D.');
    say('crash', { message: String(e?.stack ?? e) });
    console.error(e);
  }
};
/** Sends a picture of the current view to the app. */
window.takePhoto = () => {
  const seen = mark.visible;
  mark.visible = false;
  draw(true);
  mark.visible = seen;
  say('photo', { data: renderer.domElement.toDataURL('image/jpeg', 0.92) });
};
window.engineState = () => ({ mode, level, me: { ...me }, here, quick, fineOk, probes: probes.size, jobs: jobs.length });
/** Counts one plain picture, for checks of speed. */
window.engineCost = () => {
  draw(false);
  return { draws: renderer.info.render.calls, triangles: renderer.info.render.triangles };
};
window.engineStep = (dx, dz) => step(dx, dz); // used by automated checks

try {
  start();
  say('loaded');
} catch (e) {
  fail('This phone cannot show 3D graphics. The 2D plan still works.');
  say('crash', { message: String(e?.stack ?? e) });
}
