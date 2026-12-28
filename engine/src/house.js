import * as THREE from 'three';
import { Kit, curtain } from './kit.js';
import { loadModel, loadTree } from './packs.js';
import { addFurniture, WALK_OVER } from './furniture.js';
import { buildTop, doorCanopy, featureBay, windowTrim } from './facade.js';

export const FT = 0.3048;
export const STOREY = 10; // feet, floor to floor
const WALL_TOP = 9.5, EXT = 0.5, INT = 0.4;
const FLOOR_OF = {
  living: 'floorTile', lounge: 'floorTile', kitchen: 'floorTile', bedroom: 'floorWood', study: 'floorWood', dressing: 'floorWood',
  passage: 'floorTile', bath: 'bathFloor', pooja: 'counter', store: 'floorTile', balcony: 'outside2', parking: 'paving',
};

/** Builds all geometry, plus what the walkthrough needs to stop at walls. */
export async function buildHouse(plan, materials) {
  const floors = plan.floors.map((floor, i) => buildFloor(plan, floor, i, materials));
  const site = buildSite(plan, materials), roof = buildRoof(plan, materials);
  // Everything is laid out first, so only the models in use are loaded.
  const kits = [...floors.flatMap((f) => [f.body, f.ceiling]), site.kit, roof];
  const names = [...new Set(kits.flatMap((k) => k.models.map((m) => m.name)))], library = {};
  await Promise.all(names.map(async (n) => (library[n] = await loadModel(n))));
  const root = new THREE.Group();
  // Trees are cut-out photos that turn to face the viewer.
  const trees = new THREE.Group();
  if (site.trees) {
    const t = await loadTree();
    materials.tree.map = t.map;
    for (const [x, z, h, y = -0.75] of site.trees) {
      const m = new THREE.Mesh(new THREE.PlaneGeometry(h * t.ratio * FT, h * FT).translate(0, (h / 2 - 0.3) * FT, 0), materials.tree);
      m.position.set(x * FT, y * FT, z * FT);
      m.castShadow = true;
      trees.add(m);
    }
    root.add(trees);
  }
  const done = (kit) => {
    const g = kit.build(library);
    root.add(g);
    return g;
  };
  return {
    root,
    floors: floors.map((f) => ({ ...f, body: done(f.body), ceiling: done(f.ceiling) })),
    site: done(site.kit),
    roof: done(roof),
    yard: site.solids,
    trees,
  };
}

function solidParts(wall) {
  // The wall with its openings cut out: [from, to, bottom, top].
  const parts = [];
  let at = 0;
  const len = wall.to - wall.from;
  for (const o of [...wall.openings].sort((a, b) => a.from - b.from)) {
    if (o.from > at) parts.push([at, o.from, 0, WALL_TOP]);
    if (o.sill > 0) parts.push([o.from, o.to, 0, o.sill]);
    parts.push([o.from, o.to, o.head, WALL_TOP]);
    at = o.to;
  }
  if (at < len) parts.push([at, len, 0, WALL_TOP]);
  return parts;
}

function buildFloor(plan, floor, index, materials) {
  const k = new Kit(materials), top = new Kit(materials);
  const y0 = index * STOREY, rooms = new Map(floor.rooms.map((r) => [r.id, r]));
  const solids = [];
  const last = index === plan.floors.length - 1;

  for (const r of floor.rooms) {
    const cx = r.x + r.w / 2, cz = r.y + r.d / 2;
    if (r.type === 'stair') {
      if (index === 0) k.at(0, 0, 0).box('floorTile', cx, y0 - 0.4, cz, r.w, 0.4, r.d);
      if (!last) addStairs(k, floor, r, y0);
      if (index > 0 && last) stairRail(k, floor, r, y0);
    } else {
      k.at(0, 0, 0).box(FLOOR_OF[r.type] ?? 'floorTile', cx, y0 - 0.1, cz, r.w, 0.1, r.d);
      k.box('concrete', cx, y0 - 0.5, cz, r.w, 0.4, r.d);
    }
    if (r.type === 'stair' && !last) continue;
    if (r.type !== 'balcony' || !last) top.at(0, 0, 0).box('ceiling', cx, y0 + WALL_TOP - 0.06, cz, r.w, 0.05, r.d);
    if (['balcony', 'stair', 'parking'].includes(r.type)) continue;
    const fan = ['living', 'lounge', 'bedroom', 'study'].includes(r.type);
    if (fan && Math.min(r.w, r.d) > 8) {
      falseCeiling(top, r, y0);
      top.at(cx, y0, cz).model('fan', 0, WALL_TOP - 1.72, 0, { turn: cx });
    } else {
      top.at(0, 0, 0).cyl('ceramic', cx, y0 + WALL_TOP - 0.13, cz, 0.34, 0.07, 0.34, 32).cyl('lamp', cx, y0 + WALL_TOP - 0.14, cz, 0.28, 0.05, 0.28, 32);
    }
  }
  for (const f of floor.furniture) {
    if (f.type === 'dining') top.at(f.x, y0, f.y).model('pendant', 0, WALL_TOP - 2.65, 0, { height: 2.62 });
  }

  const bay = plan.kind === 'flat' ? null : featureBay(plan), front = plan.building.y + plan.building.d;
  for (const w of floor.walls) {
    const clad = bay && !w.vertical && w.to > bay[0] + 0.1 && w.from < bay[1] - 0.1 && w.at > front - 8;
    addWall(k, w, rooms, y0, solids, clad ? 'feature' : 'outside');
  }
  if (index === 0 || floor.rooms.some((r) => r.type === 'balcony')) addPillars(k, floor, y0, solids);

  for (const f of floor.furniture) {
    addFurniture(k, f, y0);
    if (WALK_OVER.has(f.type)) continue;
    const sx = f.turn % 2 ? f.d : f.w, sz = f.turn % 2 ? f.w : f.d;
    solids.push([f.x - sx / 2, f.y - sz / 2, f.x + sx / 2, f.y + sz / 2]);
  }
  return { body: k, ceiling: top, solids, rooms: floor.rooms };
}

/** A dropped border with a warm light cove and small spotlights. */
function falseCeiling(k, r, y0) {
  const m = 1.5, y = y0 + WALL_TOP - 0.5, cx = r.x + r.w / 2, cz = r.y + r.d / 2, inset = 0.2;
  const w = r.w - 2 * inset, d = r.d - 2 * inset;
  k.at(0, 0, 0);
  for (const s of [-1, 1]) {
    k.box('ceiling', cx + s * (w / 2 - m / 2), y, cz, m, 0.32, d).box('ceiling', cx, y, cz + s * (d / 2 - m / 2), w - 2 * m, 0.32, m);
    k.box('lamp', cx + s * (w / 2 - m + 0.12), y + 0.33, cz, 0.06, 0.04, d - 2 * m + 0.2).box('lamp', cx, y + 0.33, cz + s * (d / 2 - m + 0.12), w - 2 * m + 0.2, 0.04, 0.06);
  }
  const nx = Math.max(2, Math.round(w / 5)), nz = Math.max(2, Math.round(d / 5));
  for (let i = 0; i < nx; i++) for (let j = 0; j < nz; j++) {
    if (i > 0 && i < nx - 1 && j > 0 && j < nz - 1) continue;
    const x = cx - w / 2 + m / 2 + ((w - m) * i) / (nx - 1), z = cz - d / 2 + m / 2 + ((d - m) * j) / (nz - 1);
    k.cyl('ceramic', x, y - 0.025, z, 0.2, 0.04, 0.2, 24).cyl('lamp', x, y - 0.035, z, 0.14, 0.03, 0.14, 24);
  }
}

function addWall(k, w, rooms, y0, solids, cover) {
  const len = w.to - w.from;
  // Local x runs along the wall and +z faces room b (vertical walls: room b is at +x).
  const place = () => (w.vertical ? k.at(w.at, y0, w.from, 1) : k.at(w.from, y0, w.at, 0));
  const X = (s) => (w.vertical ? -s : s); // a quarter turn sends local +x to world -z
  const a = rooms.get(w.a), b = rooms.get(w.b);
  const solid = (s, e, half) =>
    solids.push(w.vertical ? [w.at - half, w.from + s, w.at + half, w.from + e] : [w.from + s, w.at - half, w.from + e, w.at + half]);
  place();

  if (w.kind === 'rail') {
    k.box('outside', X(len / 2), 0, 0, len + 0.3, 0.6, 0.3);
    k.box('glass', X(len / 2), 0.6, 0, len, 2.5, 0.06).box('metal', X(len / 2), 3.1, 0, len + 0.2, 0.12, 0.16);
    for (let i = 0; i <= Math.ceil(len / 4); i++) k.box('metal', X((len * i) / Math.ceil(len / 4)), 0.6, 0, 0.1, 2.5, 0.1);
    solid(0, len, 0.2);
    return;
  }

  const thick = w.kind === 'external' ? EXT : INT;
  const open = (r) => !r || r.type === 'parking' || r.type === 'balcony';
  for (const [s, e, lo, hi] of solidParts(w)) {
    // Ends run past the corner so perpendicular walls close up.
    const from = s === 0 ? -thick / 2 + 0.01 : s, to = e === len ? len + thick / 2 - 0.01 : e;
    k.box('wall', X((from + to) / 2), lo, 0, to - from, hi - lo, thick);
    for (const [room, dir] of [[a, -1], [b, 1]]) {
      const z = dir * (thick / 2);
      if (open(room) && w.kind === 'external') {
        const grow = room ? 0 : 0.14;
        k.box(dir === 1 ? cover : 'outside', X((from + to) / 2), lo === 0 ? -0.5 : lo, z + dir * 0.07, to - from + (s === 0 ? grow : 0) + (e === len ? grow : 0), hi - lo + (lo === 0 ? 0.5 : 0) + (hi === WALL_TOP ? 0.5 : 0), 0.14);
      } else if (room?.type === 'bath') {
        if (lo < 7) k.box('bathTile', X((s + e) / 2), lo, z + dir * 0.02, e - s, Math.min(hi, 7.5) - lo, 0.04);
      } else if (lo === 0) {
        k.box('skirting', X((s + e) / 2), 0, z + dir * 0.03, e - s, 0.32, 0.06);
      }
    }
    if (lo < 5 && hi > 1) solid(s === 0 ? -thick / 2 : s, e === len ? len + thick / 2 : e, thick / 2);
  }
  for (const o of w.openings) {
    if (o.kind === 'window') solid(o.from, o.to, thick / 2);
    addOpening(k, o, X, thick, a, b, w.kind === 'external');
  }
}

function addOpening(k, o, X, thick, a, b, external) {
  const mid = X((o.from + o.to) / 2), w = o.to - o.from, h = o.head - o.sill;
  const frame = o.kind === 'window' || o.kind === 'slider' ? 'dark' : 'wood';
  if (o.kind === 'archway') return;
  const t = o.kind === 'window' ? 0.16 : 0.12, deep = thick + (o.kind === 'window' ? 0 : 0.12);
  for (const s of [o.from + t / 2, o.to - t / 2]) k.box(frame, X(s), o.sill, 0, t, h, deep);
  k.box(frame, mid, o.head - t, 0, w, t, deep);

  const outsideDir = !a || a.type === 'balcony' ? -1 : 1;
  if (o.kind === 'window') {
    k.box(frame, mid, o.sill, 0, w, t, thick).box('glass', mid, o.sill, 0, w - 0.2, h, 0.04);
    if (w > 2.5) k.box(frame, mid, o.sill, 0, 0.1, h, 0.14);
    k.box('counter', mid, o.sill - 0.1, -outsideDir * (thick / 2 + 0.03), w + 0.1, 0.1, 0.2);
    if (external) windowTrim(k, mid, w, o.sill, o.head, outsideDir * (thick / 2 + 0.14), outsideDir);
  }
  const inside = a && b ? (a.type === 'balcony' ? b : a) : a ?? b;
  if ((o.kind === 'window' && w > 3 && ['living', 'lounge', 'bedroom', 'study'].includes(inside.type)) || o.kind === 'slider') {
    const z = -outsideDir * (thick / 2 + 0.42), low = o.sill < 2 ? 0.1 : o.sill - 0.6;
    k.add('metal', new THREE.CylinderGeometry(0.05, 0.05, w + 1.2, 10), mid, o.head + 0.75, z, 0, 0, Math.PI / 2);
    for (const s of [-1, 1]) {
      const cw = Math.min(1.7, w * 0.27);
      k.add('curtain', curtain(cw, o.head + 0.7 - low), mid + s * (w / 2 + 0.35 - cw / 2), (o.head + 0.7 + low) / 2, z);
    }
  }
  if (o.kind === 'slider') {
    for (const [s, z] of [[-0.25, -0.08], [-0.2, 0.08]]) {
      const x = mid + s * w;
      k.box('glass', x, 0, z, w / 2, h - 0.1, 0.05);
      for (const e of [-1, 1]) k.box('dark', x + (e * w) / 4, 0, z, 0.12, h - 0.1, 0.08);
    }
  }
  if (o.kind === 'door' || o.kind === 'entrance') {
    // Hinged at the corner end and left open against the side wall.
    const into = o.kind === 'entrance' ? -outsideDir : !b || b.type === 'passage' ? -1 : 1;
    const dw = w - 2 * t, hinge = X(o.from + t);
    k.box('wood', hinge + X(0.07), 0.04, into * (thick / 2 + dw / 2), 0.14, h - 0.2, dw);
    for (const [lo, tall] of [[0.6, 2.2], [3.3, 3]]) for (const s of [-1, 1]) k.box('wood', hinge + X(0.07 + s * 0.075), lo, into * (thick / 2 + dw / 2), 0.03, tall, dw - 0.9, 0.012);
    for (const s of [-1, 1]) k.box('metal', hinge + X(0.07 + s * 0.12), 3.2, into * (thick / 2 + dw - 0.3), 0.08, 0.1, 0.4);
    if (o.kind === 'entrance' && external) {
      doorCanopy(k, mid, w, h, outsideDir * (thick / 2 + 0.14), outsideDir);
      k.box('lamp', mid + w / 2 + 0.6, 5.6, outsideDir * (thick / 2 + 0.25), 0.3, 0.7, 0.3, 0.05);
      k.box('concrete', mid, -0.5, outsideDir * 1.6, w + 1.4, 0.46, 2.6);
    }
  }
}

function addPillars(k, floor, y0, solids) {
  for (const r of floor.rooms) {
    if (r.type !== 'parking' && r.type !== 'balcony') continue;
    for (const [x, z] of [[r.x, r.y], [r.x + r.w, r.y], [r.x, r.y + r.d], [r.x + r.w, r.y + r.d]]) {
      const walled = floor.walls.some((w) => w.kind !== 'rail' &&
        (w.vertical ? w.at === x && w.from <= z && w.to >= z : w.at === z && w.from <= x && w.to >= x));
      if (walled) continue;
      k.at(0, 0, 0).box('feature', x, y0 - 0.5, z, 0.9, STOREY, 0.9);
      solids.push([x - 0.45, z - 0.45, x + 0.45, z + 0.45]);
    }
  }
}

// ---- Stairs: two flights with a landing, entered from the passage. ----

export function stairFrame(floor, r) {
  const p = floor.rooms.find((o) => o.type === 'passage');
  const over = (a0, a1, b0, b1) => Math.min(a1, b1) - Math.max(a0, b0);
  const sideways = over(p.y, p.y + p.d, r.y, r.y + r.d) > 0 && (p.x === r.x + r.w || p.x + p.w === r.x);
  // [run] is the distance in from the passage, [across] the position along it.
  const run = sideways ? r.w : r.d, across = sideways ? r.d : r.w;
  const near = sideways ? p.x > r.x : p.y > r.y; // the passage is on the high side
  const local = (x, z) => {
    const u = sideways ? x - r.x : z - r.y;
    return [near ? run - u : u, sideways ? z - r.y : x - r.x];
  };
  const world = (u, v) => {
    const q = near ? run - u : u;
    return sideways ? [r.x + q, r.y + v] : [r.x + v, r.y + q];
  };
  const steps = 9, start = 0.4, tread = Math.min(0.92, (run - start - 3) / (steps - 1));
  return { run, across, sideways, local, world, steps, start, tread, landing: start + tread * (steps - 1) };
}

/** Possible standing heights at a point inside the stairs, for flights below the top floor. */
export function stairHeights(s, x, z, storeys) {
  const [u, v] = s.local(x, z);
  const t = Math.max(0, Math.min(1, (u - s.start) / (s.landing - s.start)));
  const out = [];
  for (let i = 0; i < storeys - 1; i++) {
    const half = (t * STOREY) / 2;
    if (t >= 1) out.push((i + 0.5) * STOREY);
    else out.push(v < s.across / 2 ? i * STOREY + half : (i + 1) * STOREY - half);
  }
  return out;
}

function addStairs(k, floor, r, y0) {
  const s = stairFrame(floor, r), rise = STOREY / (s.steps * 2), half = s.across / 2;
  k.at(0, 0, 0);
  const slab = (mat, u0, u1, v0, v1, y, h) => {
    const [x0, z0] = s.world(u0, v0), [x1, z1] = s.world(u1, v1);
    k.box(mat, (x0 + x1) / 2, y, (z0 + z1) / 2, Math.abs(x1 - x0), h, Math.abs(z1 - z0));
  };
  for (let i = 0; i < s.steps - 1; i++) {
    const u0 = s.start + i * s.tread, u1 = u0 + s.tread;
    const up = y0 + (i + 1) * rise, down = y0 + STOREY - (i + 1) * rise;
    slab('concrete', u0, u1, 0.3, half - 0.15, up - rise * 1.6, rise * 1.5);
    slab('counter', u0 - 0.08, u1, 0.25, half - 0.12, up - 0.1, 0.12);
    slab('concrete', u0, u1, half + 0.15, s.across - 0.3, down - rise * 1.6, rise * 1.5);
    slab('counter', u0 - 0.08, u1, half + 0.12, s.across - 0.25, down - 0.1, 0.12);
    if (i % 2 === 0) {
      slab('metal', u0 + 0.3, u0 + 0.38, half - 0.24, half - 0.16, up, 2.9);
      slab('metal', u0 + 0.3, u0 + 0.38, half + 0.16, half + 0.24, down, 2.9);
    }
  }
  slab('counter', s.landing, s.run - 0.2, 0.2, s.across - 0.2, y0 + STOREY / 2 - 0.3, 0.32);
  // Handrails follow each flight.
  const length = Math.hypot(s.landing - s.start, STOREY / 2);
  for (const [v, from, to] of [[half - 0.2, 0, STOREY / 2], [half + 0.2, STOREY, STOREY / 2]]) {
    const [x0, z0] = s.world(s.start, v), [x1, z1] = s.world(s.landing, v);
    const bar = new THREE.BoxGeometry(0.16, 0.12, length);
    const dir = new THREE.Vector3(x1 - x0, to - from, z1 - z0).normalize();
    bar.applyQuaternion(new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().lookAt(dir, new THREE.Vector3(), new THREE.Vector3(0, 1, 0))));
    k.add('wood', bar, (x0 + x1) / 2, y0 + (from + to) / 2 + 3, (z0 + z1) / 2);
  }

}

/** On the top floor, guards the drop beside the arriving flight. */
function stairRail(k, floor, r, y0) {
  const s = stairFrame(floor, r);
  const [x0, z0] = s.world(0.15, 0.3), [x1, z1] = s.world(0.15, s.across / 2 - 0.2);
  k.at(0, 0, 0).box('glass', (x0 + x1) / 2, y0, (z0 + z1) / 2, Math.abs(x1 - x0) + 0.06, 3, Math.abs(z1 - z0) + 0.06);
  k.box('wood', (x0 + x1) / 2, y0 + 3, (z0 + z1) / 2, Math.abs(x1 - x0) + 0.16, 0.12, Math.abs(z1 - z0) + 0.16);
}

// ---- Roof, garden, boundary and road. ----

function buildRoof(plan, materials) {
  const k = new Kit(materials);
  if (plan.kind !== 'flat') buildTop(k, plan);
  return k;
}

function buildSite(plan, materials) {
  const k = new Kit(materials), { w, d } = plan.plot, b = plan.building, solids = [];
  k.at(0, 0, 0);
  if (plan.kind === 'flat') {
    k.box('concrete', w / 2, -1, d / 2, w + 1.4, 0.5, d + 1.4);
    // The flat is a few floors up, so the garden below shows from its windows.
    k.box('grass', w / 2, -42, d / 2, 900, 0.4, 900).box('road', w / 2, -41.7, d + 45, 900, 0.3, 24);
    // The front door opens onto the building's lobby.
    const e = entrance(plan);
    if (e) {
      const deep = 7, wide = 8, at = (out, side) => [e.x - e.dx * out + e.dz * side, e.z - e.dz * out + e.dx * side];
      const part = (mat, out, side, y, lo, h, ls) => k.box(mat, ...((p) => [p[0], y, p[1]])(at(out, side)), e.dx ? lo : ls, h, e.dx ? ls : lo);
      part('floorTile', deep / 2 + 0.3, 0, -0.1, deep, 0.1, wide);
      part('concrete', deep / 2 + 0.3, 0, -0.5, deep, 0.4, wide);
      part('ceiling', deep / 2 + 0.3, 0, WALL_TOP, deep, 0.2, wide);
      part('wall', deep + 0.3, 0, 0, 0.3, WALL_TOP, wide);
      for (const s of [-1, 1]) part('wall', deep / 2 + 0.3, (s * wide) / 2, 0, deep, WALL_TOP, 0.3);
      part('wood', deep + 0.1, 0, 0, 0.14, 7, 3.4);
      part('lamp', deep / 2, 0, WALL_TOP - 0.05, 1.2, 0.05, 1.2);
    }
    const far = [];
    for (let i = 0; i < 16; i++) far.push([w / 2 + Math.sin(i * 2.4) * (60 + i * 6), d / 2 + Math.cos(i * 2.4) * (60 + i * 6), 30 + (i % 4) * 4, -41.5]);
    return { kit: k, solids, trees: far };
  }
  const front = b.y + b.d;
  k.box('grass', w / 2, -1.1, d / 2, w + 900, 0.4, d + 900);
  k.box('road', w / 2, -0.98, d + 17, w + 900, 0.36, 20);
  for (let x = -200; x < w + 200; x += 10) k.box('line', x, -0.62, d + 17, 4, 0.02, 0.4);
  k.box('paving', w / 2, -0.95, d + 3.5, w + 900, 0.45, 5);

  const porch = plan.floors[0].rooms.find((r) => r.type === 'parking');
  const door = entrance(plan);
  const driveX = porch ? porch.x + porch.w / 2 : plan.carInYard ? (door && door.x > w / 2 ? w * 0.27 : w * 0.73) : null;
  if (d - front > 0.5) {
    if (driveX !== null) k.box('paving', driveX, -0.75, (front + d) / 2, 9, 0.3, d - front);
    if (door) k.box('paving', door.x, -0.75, (front + d) / 2, 4, 0.28, d - front);
  }
  if (plan.carInYard && !porch && driveX !== null && d - front > 14) {
    const z = d - 9;
    k.at(driveX, -0.45, z).model('car', 0, 0, 0, { turn: Math.PI / 2 });
    k.at(0, 0, 0);
    solids.push([driveX - 3, z - 7.5, driveX + 3, z + 7.5]);
  }
  // On a shared side, the neighbour's house stands against ours.
  const shared = plan.shared ?? [false, false];
  shared.forEach((on, i) => {
    if (!on) return;
    const nw = 24, nh = plan.floors.length * STOREY - (i ? 0 : 1.5), x = i ? b.x + b.w + 0.45 + nw / 2 : b.x - 0.45 - nw / 2, z = b.y + b.d / 2 - 1;
    k.box('outside', x, -0.7, z, nw, nh + 3.2, b.d - 2).box('concrete', x, nh + 2.5, z, nw + 0.3, 0.2, b.d - 1.7);
    for (let f = 0; f * STOREY + 8 < nh; f++) for (const s of [-0.25, 0.25]) {
      const at = z + b.d / 2 - 1, y = f * STOREY + 2.5;
      k.box('dark', x + s * nw, y, at, 5, 4.5, 0.2).box('glass', x + s * nw, y + 0.15, at + 0.1, 4.7, 4.2, 0.06).box('outside2', x + s * nw, y + 4.7, at + 0.7, 6, 0.22, 1.4);
    }
  });
  // Boundary wall, open where the gate stands.
  const wall = (x0, z0, x1, z1) => {
    const lx = Math.abs(x1 - x0), lz = Math.abs(z1 - z0);
    if (lx + lz < 0.4) return;
    k.box('outside', (x0 + x1) / 2, -0.7, (z0 + z1) / 2, lx + 0.4, 4.2, lz + 0.4).box('outside2', (x0 + x1) / 2, 3.5, (z0 + z1) / 2, lx + 0.6, 0.18, lz + 0.6);
    solids.push([Math.min(x0, x1) - 0.2, Math.min(z0, z1) - 0.2, Math.max(x0, x1) + 0.2, Math.max(z0, z1) + 0.2]);
  };
  // Where the house stands on the boundary, its own wall is the boundary.
  const beside = b.x >= 1.5 ? -0.3 : front + 0.5, back = b.y >= 1.5 ? -0.3 : b.y;
  if (b.y >= 1.5) wall(-0.3, -0.3, w + 0.3, -0.3);
  if (b.x >= 1.5 || d - front >= 3) for (const x of [-0.3, w + 0.3]) wall(x, Math.max(beside, back), x, d + 0.3);
  if (d - front >= 3) {
    const gates = [driveX !== null && [driveX - 5, driveX + 5], door && [door.x - 2, door.x + 2]].filter(Boolean).sort((p, q) => p[0] - q[0]);
    let at = -0.3;
    for (const [g0, g1] of gates) {
      if (g0 > at) wall(at, d + 0.3, g0, d + 0.3);
      const from = Math.max(at, g0);
      for (let x = from + 0.3; x < g1 - 0.1; x += 0.5) k.box('dark', x, -0.4, d + 0.3, 0.08, 3.6, 0.08);
      at = Math.max(at, g1);
    }
    if (at < w + 0.3) wall(at, d + 0.3, w + 0.3, d + 0.3);
  }

  // Trees along the road and planting in the garden.
  const trees = [[-13, d - 3, 24], [w + 24, d - 34, 23], [w * 0.3, -20, 26], [w + 17, d * 0.1, 23], [-16, d * 0.2, 25], [w * 0.9, -24, 22], [-34, -30, 27], [w + 38, -34, 26]];
  // A line of trees behind closes off the view.
  for (let i = 0; i < 26; i++) trees.push([w / 2 - 170 + i * 14 + Math.sin(i * 7) * 5, -62 - (i % 3) * 14, 26 + ((i * 5) % 9)]);
  for (const s of [-1, 1]) for (let i = 0; i < 6; i++) trees.push([w / 2 + s * (w / 2 + 62 + (i % 2) * 16), d - 4 - i * 17, 24 + ((i * 7) % 8)]);
  for (const t of trees) {
    // Keep planting clear of the neighbours' houses.
    if (shared[0] && t[0] < b.x && t[0] > b.x - 40 && t[1] < d) t[0] -= 34;
    if (shared[1] && t[0] > b.x + b.w && t[0] < b.x + b.w + 40 && t[1] < d) t[0] += 34;
  }
  if (d - front >= 4) {
    for (let x = 1.8; x < w - 1; x += 2.6) {
      if (driveX !== null && Math.abs(x - driveX) < 6) continue;
      if (door && Math.abs(x - door.x) < 3.2) continue;
      k.at(x, -0.75, d - 1.4).model(Math.round(x) % 2 ? 'plantA' : 'plantB', 0, 0, 0, { height: 2.6, turn: x });
    }
  }
  return { kit: k, solids, trees };
}

/** The main door: where it is and which way leads in. */
export function entrance(plan) {
  for (const w of plan.floors[0].walls) {
    const o = w.openings.find((e) => e.kind === 'entrance');
    if (!o) continue;
    const mid = w.from + (o.from + o.to) / 2, dir = w.a ? -1 : 1;
    return w.vertical ? { x: w.at, z: mid, dx: dir, dz: 0 } : { x: mid, z: w.at, dx: 0, dz: dir };
  }
  return null;
}
