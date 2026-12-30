import * as THREE from 'three';
import { Kit } from './kit.js';

// The street around a home: neighbours, trees and distant buildings. All of it
// is made here from simple shapes. Whatever would hide the home is left out
// while it is in the way (see main.js).

const WALLS = ['#efe6d4', '#e9d6c0', '#dfe3e2', '#f1ece2', '#d9c1a4', '#cfd8d2', '#e8cdb9', '#dcd8cf'];
const rand = (seed) => {
  let s = seed * 9301 + 49297;
  return () => ((s = (s * 9301 + 49297) % 233280) / 233280);
};

/** A plain Indian street house. [face] is 1 when its front looks to +z. */
function neighbour(k, materials, x, z, w, d, floors, face, seed) {
  const r = rand(seed), wall = `c:outside:${WALLS[seed % WALLS.length]}`, trim = seed % 3 ? 'outside2' : 'concrete', h = floors * 10;
  materials.tinted('outside', WALLS[seed % WALLS.length]);
  k.at(x, -0.7, z, face > 0 ? 0 : 2);
  k.box('concrete', 0, 0, 0, w + 0.6, 1.2, d + 0.6).box(wall, 0, 1.2, 0, w, h, d).box(trim, 0, 1.2 + h, 0, w + 0.8, 0.45, d + 0.8);
  // Parapet, stair tower and water tank.
  for (const s of [-1, 1]) k.box(wall, (s * (w - 0.4)) / 2, h + 1.6, 0, 0.4, 2.8, d).box(wall, 0, h + 1.6, (s * (d - 0.4)) / 2, w, 2.8, 0.4);
  k.box(wall, w * 0.24, h + 1.6, -d * 0.2, w * 0.3, 8, d * 0.26).box(trim, w * 0.24, h + 9.6, -d * 0.2, w * 0.34, 0.4, d * 0.3).cyl('dark', -w * 0.25, h + 2.6, -d * 0.25, 1.9, 4, 1.8, 14);
  const window = (px, py, pz, ww, hh, turn) => {
    const flat = turn ? [0.3, ww] : [ww, 0.3], out = turn ? [Math.sign(px) * 0.06, 0] : [0, Math.sign(pz) * 0.06];
    k.box('dark', px, py, pz, flat[0], hh, flat[1]).box('pane', px + out[0], py + 0.18, pz + out[1], turn ? 0.3 : ww - 0.36, hh - 0.36, turn ? ww - 0.36 : 0.3);
    k.box(trim, px + out[0] * 12, py + hh + 0.3, pz + out[1] * 12, turn ? 1.7 : ww + 0.9, 0.25, turn ? ww + 0.9 : 1.7);
  };
  const open = r() > 0.4;
  for (let f = 0; f < floors; f++) {
    const y = 1.2 + f * 10;
    window(-w * 0.27, y + 2.6, d / 2, w * 0.24, 4.6);
    if (f === 0) k.box('wood', w * 0.12, y, d / 2, 3.6, 7.2, 0.3).box(trim, w * 0.12, y + 7.8, d / 2 + 1.2, 6, 0.3, 2.6);
    else {
      window(w * 0.2, y + 0.4, d / 2, w * 0.26, 6.8);
      const bw = open ? w * 0.94 : w * 0.46, bx = open ? 0 : w * 0.23;
      k.box(trim, bx, y - 0.6, d / 2 + 2, bw, 0.5, 4).box('metal', bx, y + 2.9, d / 2 + 3.9, bw, 0.14, 0.14);
      for (let i = 0; i <= bw / 1.1; i++) k.box('dark', bx - bw / 2 + 0.05 + i * 1.1, y, d / 2 + 3.9, 0.07, 2.9, 0.07);
    }
    for (const s of [-1, 1]) for (const at of [-0.25, 0.22]) window((s * w) / 2, y + 3, at * d, 4, 4, true);
    window(-w * 0.2, y + 3, -d / 2, 4, 4);
    window(w * 0.22, y + 3, -d / 2, 4, 4);
  }
  // Front wall with a gate.
  const yard = d / 2 + 9;
  k.box(wall, -w * 0.2, 0, yard, w * 0.6, 4.4, 0.5).box(trim, -w * 0.2, 4.4, yard, w * 0.6 + 0.2, 0.25, 0.8);
  for (let i = 0; i < w * 0.36; i += 0.55) k.box('dark', w * 0.12 + i, 0.3, yard, 0.09, 4, 0.09);
}

/** Leaves on small cards, [n] of them, over a few round clumps. The cards face all ways but take light like one crown. */
function leaves(size, n, card, r, flat = 0.82) {
  const clumps = [[0, 0.08, 0, 0.27]], pos = [], nor = [], uv = [];
  for (let i = 0; i < 7; i++) {
    const t = i * 2.4 + r(), out = 0.15 + r() * 0.13;
    clumps.push([Math.cos(t) * out, (r() - 0.45) * 0.3, Math.sin(t) * out, 0.15 + r() * 0.08]);
  }
  const v = new THREE.Vector3(), at = new THREE.Vector3(), a = new THREE.Vector3(), b = new THREE.Vector3(), up = new THREE.Vector3();
  for (let i = 0; i < n; i++) {
    const c = clumps[i % clumps.length], h = r() * 2 - 0.85, t = r() * 6.283, ring = Math.sqrt(Math.max(0, 1 - h * h)), deep = 0.72 + r() * 0.32;
    v.set(Math.cos(t) * ring, h, Math.sin(t) * ring).normalize();
    at.set(c[0] + v.x * c[3] * deep, (c[1] + v.y * c[3] * deep) * flat, c[2] + v.z * c[3] * deep).multiplyScalar(size);
    a.set(r() - 0.5, r() - 0.5, r() - 0.5).cross(v).normalize();
    b.copy(v).cross(a).addScaledVector(v, (r() - 0.5) * 1.1).normalize();
    const s = card * (0.7 + r() * 0.6) * 0.5;
    up.copy(at).normalize().lerp(v, 0.5).add(a.clone().multiplyScalar((r() - 0.5) * 0.5)).normalize();
    // Shaded leaves lie deep and low, sunlit ones outside.
    const tone = (deep > 0.9 ? 1 : 0) + (at.y / size > -0.02 + r() * 0.12 ? 2 : 0), u0 = (tone % 2) * 0.5, v0 = tone > 1 ? 0.5 : 0;
    for (const [p, q] of [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]) {
      pos.push(at.x + (a.x * p + b.x * q) * s, at.y + (a.y * p + b.y * q) * s, at.z + (a.z * p + b.z * q) * s);
      nor.push(up.x, up.y, up.z);
      uv.push(u0 + (p + 1) * 0.25, v0 + (q + 1) * 0.25);
    }
  }
  const g = new THREE.BufferGeometry();
  for (const [name, list, size] of [['position', pos, 3], ['normal', nor, 3], ['uv', uv, 2]]) g.setAttribute(name, new THREE.Float32BufferAttribute(list, size));
  g.userData.ownUV = true;
  return g;
}

function tree(k, x, y, z, size, seed, fine = false) {
  const r = rand(seed + 1), lean = (r() - 0.5) * 0.12;
  k.at(x, y, z);
  k.add('bark', new THREE.CylinderGeometry(size * 0.018, size * 0.034, size * 0.5, fine ? 9 : 5), 0, size * 0.25, 0, lean, 0, lean);
  if (fine) for (let i = 0; i < 5; i++) {
    const g = new THREE.CylinderGeometry(size * 0.006, size * 0.016, size * 0.34, 6);
    g.translate(0, size * 0.17, 0);
    const t = i * 1.256 + r();
    k.add('bark', g, 0, size * (0.34 + i * 0.025), 0, Math.cos(t) * 0.7, 0, Math.sin(t) * 0.7);
  }
  k.add(seed % 2 ? 'leaves' : 'leaves2', leaves(size, fine ? 820 : 64, size * (fine ? 0.095 : 0.25), r), 0, size * 0.66, 0);
}

/** A round garden shrub, [size] feet wide. */
export function shrub(k, x, y, z, size, seed) {
  k.at(x, y, z).add(seed % 2 ? 'leaves' : 'leaves2', leaves(size * 1.25, 150, size * 0.24, rand(seed + 5), 0.8), 0, size * 0.36, 0);
}

/** Kits by when they show: [near] can hide one by one, [across] only from inside, [far] always. */
export function layAround(plan, materials) {
  const { w, d } = plan.plot, near = [], far = new Kit(materials), across = new Kit(materials);
  const put = (x, z, bw, bd, floors, face, seed) => {
    const k = new Kit(materials);
    neighbour(k, materials, x, z, bw, bd, floors, face, seed);
    near.push({ kit: k, box: [x - bw / 2 - 2, z - bd / 2 - 2, x + bw / 2 + 2, z + bd / 2 + 11, floors * 10 + 9] });
  };
  if (plan.kind === 'flat') {
    // From a few floors up: roofs and towers down to the horizon.
    const r = rand(7);
    for (let i = 0; i < 90; i++) {
      const a = r() * 6.283, far0 = 110 + r() * 420, x = w / 2 + Math.cos(a) * far0, z = d / 2 + Math.sin(a) * far0;
      const bw = 26 + r() * 26, bd = 26 + r() * 22, h = 22 + r() * (far0 > 260 ? 75 : 34), tone = `c:outside:${WALLS[i % WALLS.length]}`;
      if (Math.abs(z - (d + 45)) < 12 + bd / 2) continue;
      materials.tinted('outside', WALLS[i % WALLS.length]);
      far.at(x, -41.6, z).box(tone, 0, 0, 0, bw, h, bd).box('concrete', 0, h, 0, bw + 1, 1, bd + 1).box(tone, bw * 0.2, h + 1, 0, 9, 7, 9);
      for (let y = 4; y < h - 5; y += 10) for (const s of [-1, 1]) {
        far.box('pane', 0, y, (s * bd) / 2, bw * 0.8, 4.2, 0.4).box('pane', (s * bw) / 2, y, 0, 0.4, 4.2, bd * 0.8);
        for (const e of [-0.2, 0.2]) far.box(tone, e * bw, y - 0.1, (s * bd) / 2, 2, 4.4, 0.8).box(tone, (s * bw) / 2, y - 0.1, e * bd, 0.8, 4.4, 2);
      }
    }
    for (let i = 0; i < 70; i++) {
      const a = r() * 6.283, out = 60 + r() * 330, z = d / 2 + Math.sin(a) * out;
      if (Math.abs(z - (d + 45)) > 16) tree(far, w / 2 + Math.cos(a) * out, -41.6, z, 20 + r() * 12, i);
    }
    return { near, across, far };
  }
  const shared = plan.shared ?? [false, false];
  // Beside the home, across a gap; a shared side already has its neighbour.
  put(shared[0] ? -46 : -34, d - 24, 27, 32, 2, 1, 3);
  put(shared[1] ? w + 48 : w + 35, d - 25, 28, 33, 1 + (plan.floors.length > 1), 1, 5);
  put(-82, d - 25, 30, 34, 1, 1, 8);
  put(w + 84, d - 24, 27, 31, 2, 1, 10);
  for (let i = 0; i < 4; i++) put(w / 2 - 66 + i * 44, -44 - (i % 2) * 4, 28, 30, 1 + ((i + 1) % 2), -1, 12 + i);
  for (let i = 0; i < 5; i++) neighbour(across, materials, w / 2 - 88 + i * 44 + (i % 2) * 3, d + 63, 29, 31, 1 + (i % 2), -1, 20 + i);
  across.at(0, 0, 0).box('paving', w / 2, -0.95, d + 30.5, w + 500, 0.45, 5);
  // A green edge far away, where the ground would otherwise just end.
  const r = rand(3);
  for (let i = 0; i < 90; i++) {
    const a = (i / 90) * 6.283, out = 330 + r() * 110;
    tree(far, w / 2 + Math.cos(a) * out, -21, d / 2 + Math.sin(a) * out, 36 + r() * 28, i);
  }
  const street = [[-14, d + 5], [-60, d + 4], [w + 62, d + 5], [-20, -20], [w + 22, -22], [w + 60, -70], [-60, -75]];
  street.forEach(([x, z], i) => {
    const k = new Kit(materials), size = 15 + (i % 3) * 3;
    tree(k, x, -0.8, z, size, i + 40, true);
    near.push({ kit: k, box: [x - size * 0.45, z - size * 0.45, x + size * 0.45, z + size * 0.45, size * 1.1] });
  });
  // Shrubs on the verges, and stones painted black and white along the road.
  for (let i = 0; i < 16; i++) {
    const x = i % 2 ? w + 5 + i * 5.2 + r() * 2 : -5 - i * 5.2 - r() * 2;
    shrub(far, x, -0.75, d - 0.6 - r() * 2, 2.6 + r() * 1.6, i);
  }
  far.at(0, 0, 0);
  for (let x = w / 2 - 180, i = 0; x < w / 2 + 180; x += 3, i++) for (const z of [d + 6.4, d + 27.6]) far.box(i % 2 ? 'line' : 'dark', x, -0.95, z, 2.94, 0.5, 0.8);
  // Lamp posts and wires along the road.
  far.at(0, 0, 0);
  for (let x = w / 2 - 260; x < w / 2 + 270; x += 88) {
    across.cyl('concrete', x, -0.8, d + 28.6, 0.32, 25, 0.24, 8).box('metal', x, 23.2, d + 26.4, 0.18, 0.18, 4.6).box('lamp', x, 23, d + 24.6, 0.5, 0.16, 1.5);
  }
  return { near, across, far };
}

/** Whether something in [box] (feet) stands between the eye and what it looks at. */
export function hides([x0, z0, x1, z1, high], eye, at) {
  const t0 = [0, 1];
  for (const [p, q, lo, hi] of [[eye.x, at.x, x0 - 3, x1 + 3], [eye.z, at.z, z0 - 3, z1 + 3], [eye.y, at.y, -5, high + 4]]) {
    const v = q - p;
    if (Math.abs(v) < 1e-6) {
      if (p < lo || p > hi) return false;
      continue;
    }
    const a = (lo - p) / v, b = (hi - p) / v;
    t0[0] = Math.max(t0[0], Math.min(a, b));
    t0[1] = Math.min(t0[1], Math.max(a, b));
  }
  return t0[0] < t0[1];
}
