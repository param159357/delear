import * as THREE from 'three';

// More furniture, built here. Feet, around each piece's own centre: back at -z, facing +z.

/** A round bar between two points. */
function rod(k, mat, a, b, r = 0.05) {
  const A = new THREE.Vector3(...a), B = new THREE.Vector3(...b), dir = B.clone().sub(A), len = dir.length();
  if (len < 0.02) return;
  const g = new THREE.CylinderGeometry(r, r, len, 10);
  g.applyQuaternion(new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), dir.normalize()));
  k.add(mat, g, (A.x + B.x) / 2, (A.y + B.y) / 2, (A.z + B.z) / 2);
}
const legs = (k, mat, w, d, h, t = 0.14, inset = 0.15) => {
  for (const s of [-1, 1]) for (const e of [-1, 1]) k.box(mat, s * (w / 2 - inset), 0, e * (d / 2 - inset), t, h, t);
};
const wheel = (k, x, y, z, r, t = 0.07) => {
  k.add('dark', new THREE.TorusGeometry(r, t, 10, 32), x, y, z, 0, Math.PI / 2);
  k.cyl('steel', x, y - 0.04, z, 0.07, 0.08);
};
/** A chest with [n] drawers one above the other, in [cols] columns. */
function drawers(k, w, d, y, h, n, cols = 1) {
  k.box('cabinet', 0, y, -0.03, w, h, d - 0.06);
  const dw = w / cols, dh = h / n;
  for (let c = 0; c < cols; c++) for (let i = 0; i < n; i++) {
    const x = -w / 2 + dw * (c + 0.5);
    k.box('cabinet2', x, y + dh * i + 0.03, d / 2 - 0.05, dw - 0.05, dh - 0.05, 0.08, 0.012).box('metal', x, y + dh * (i + 0.62), d / 2 + 0.01, dw * 0.35, 0.05, 0.06);
  }
}
function mattress(k, w, d, y, tint = 'throw') {
  k.soft('bedding', 0, y, 0, w - 0.1, 0.65, d - 0.1, { puff: 10 });
  k.soft(tint, 0, y + 0.45, d * 0.14, w + 0.02, 0.4, d * 0.62, { puff: 9, folds: 0.05 });
  k.soft('bedding', 0, y + 0.55, -d / 2 + 0.75, w - 0.6, 0.45, 1.1, { puff: 3.4 });
}

export const MORE = {
  lsofa(k, w, d) {
    const s = 2.9, back = (x, z, lw, ld) => k.soft('fabric', x, 0.7, z, lw, 1.65, ld, { puff: 9 });
    k.box('dark', 0, 0, -d / 2 + s / 2, w - 0.5, 0.4, s - 0.5).box('dark', w / 2 - s / 2, 0, 0, s - 0.5, 0.4, d - 0.5);
    k.box('fabric', 0, 0.38, -d / 2 + s / 2, w - 0.1, 0.5, s - 0.1, 0.1).box('fabric', w / 2 - s / 2, 0.38, s / 2, s - 0.1, 0.5, d - s, 0.1);
    back(0, -d / 2 + 0.3, w - 0.1, 0.6);
    back(w / 2 - 0.3, 0.2, 0.6, d - 0.5);
    k.soft('fabric', -w / 2 + 0.27, 0.5, -d / 2 + s / 2, 0.54, 1.45, s - 0.05, { puff: 9 });
    const n = Math.max(2, Math.round((w - s) / 2.4)), sw = (w - s - 0.5) / n;
    for (let i = 0; i < n; i++) {
      const x = -w / 2 + 0.54 + sw * (i + 0.5);
      k.soft('fabric', x, 0.86, -d / 2 + s / 2 + 0.28, sw - 0.02, 0.55, s - 0.7, { puff: 7 }).soft('fabric', x, 1.28, -d / 2 + 0.82, sw - 0.05, 1.3, 0.6, { puff: 4.5, rx: -0.14 });
    }
    k.soft('fabric', w / 2 - s / 2 - 0.25, 0.86, 0.2, s - 0.7, 0.55, d - 0.6, { puff: 9 });
    k.soft('fabric2', -w / 2 + 1.3, 1.38, -d / 2 + 1.3, 1.3, 1.25, 0.48, { puff: 3.5, rx: -0.3, ry: 0.25 }).soft('throw', w / 2 - 1.05, 1.38, d / 2 - 1.6, 0.48, 1.25, 1.3, { puff: 3.5, rz: 0.25 });
  },
  recliner(k, w, d) {
    k.box('dark', 0, 0, 0, w - 0.6, 0.35, d - 0.8).soft('fabric', 0, 0.35, 0.1, w - 1, 1.1, d - 0.5, { puff: 8 });
    k.soft('fabric', 0, 1.0, -d / 2 + 0.65, w - 0.9, 2.5, 0.8, { puff: 6, rx: -0.2 }).soft('fabric', 0, 2.75, -d / 2 + 0.5, w - 1.3, 0.8, 0.55, { puff: 4, rx: -0.2 });
    for (const s of [-1, 1]) k.soft('fabric', s * (w / 2 - 0.32), 0.3, 0.1, 0.62, 1.7, d - 0.6, { puff: 7 });
    k.soft('fabric', 0, 0.55, d / 2 - 0.25, w - 1.1, 0.75, 0.45, { puff: 6 });
  },
  diwan(k, w, d) {
    k.box('wood', 0, 0.55, 0, w, 0.45, d, 0.03);
    legs(k, 'wood', w, d, 0.6, 0.24, 0.2);
    k.box('wood', 0, 1, -d / 2 + 0.06, w, 1.3, 0.12, 0.03);
    k.soft('fabric', 0, 0.95, 0.03, w - 0.15, 0.6, d - 0.25, { puff: 12 });
    for (const s of [-1, 1]) k.add('fabric2', new THREE.CapsuleGeometry(0.38, d - 1.1, 6, 18).rotateX(Math.PI / 2), s * (w / 2 - 0.5), 1.88, 0.05);
    for (const x of [-0.3, 0.05, 0.4]) k.soft('throw', x * w * 0.6, 1.45, -d / 2 + 0.55, 1.3, 1.2, 0.42, { puff: 3.5, rx: -0.25 });
  },
  swing(k, w, d) {
    // An indoor jhoola on its own frame.
    for (const s of [-1, 1]) {
      const x = s * (w / 2 - 0.12);
      for (const e of [-1, 1]) rod(k, 'metal', [x, 0, e * (d / 2 - 0.1)], [x, 6.4, 0], 0.09);
      rod(k, 'metal', [x, 0.5, -d / 2 + 0.2], [x, 0.5, d / 2 - 0.2], 0.05);
      for (const e of [-1, 1]) rod(k, 'metal', [s * (w / 2 - 0.55), 6.35, 0], [s * (w / 2 - 0.55), 1.75, e * (d / 2 - 0.45)], 0.035);
    }
    rod(k, 'metal', [-w / 2 + 0.12, 6.4, 0], [w / 2 - 0.12, 6.4, 0], 0.1);
    k.box('wood', 0, 1.6, 0, w - 0.8, 0.16, d - 0.6, 0.04).soft('fabric', 0, 1.72, 0, w - 0.95, 0.4, d - 0.75, { puff: 10 });
    k.box('wood', 0, 2.2, -d / 2 + 0.4, w - 0.9, 0.9, 0.1, 0.03);
    k.soft('fabric2', -w * 0.24, 2.05, -d / 2 + 0.75, 1.15, 1.1, 0.42, { puff: 3.5, rx: -0.2 }).soft('throw', w * 0.24, 2.05, -d / 2 + 0.75, 1.15, 1.1, 0.42, { puff: 3.5, rx: -0.2 });
  },
  charpai(k, w, d) {
    legs(k, 'wood', w, d, 1.6, 0.26, 0.15);
    for (const s of [-1, 1]) k.box('wood', s * (w / 2 - 0.12), 1.2, 0, 0.18, 0.2, d).box('wood', 0, 1.2, s * (d / 2 - 0.12), w, 0.2, 0.18);
    for (let x = -w / 2 + 0.3; x < w / 2 - 0.2; x += 0.22) k.box('rug', x, 1.32, 0, 0.13, 0.03, d - 0.3);
    for (let z = -d / 2 + 0.3; z < d / 2 - 0.2; z += 0.22) k.box('fabric2', 0, 1.34, z, w - 0.3, 0.03, 0.13);
    k.soft('fabric', 0, 1.36, -d / 2 + 0.8, w - 0.8, 0.5, 1.1, { puff: 3.5 });
  },
  beanbag(k, w) {
    k.soft('fabric', 0, 0, 0.1, w, 1.5, w, { puff: 2.6, folds: 0.05 }).soft('fabric', 0, 0.7, -w * 0.2, w * 0.8, 1.9, w * 0.55, { puff: 2.4, rx: -0.25, folds: 0.05 });
  },
  pouffe(k, w, d) {
    k.soft('fabric', 0, 0.12, 0, w, 1.25, d, { puff: 6 }).box('dark', 0, 0, 0, w - 0.4, 0.15, d - 0.4);
  },
  rug(k, w, d) {
    k.box('fabric2', 0, 0, 0, w, 0.05, d, 0.02).box('rug', 0, 0.02, 0, w - 0.5, 0.05, d - 0.5, 0.02);
    k.box('throw', 0, 0.03, 0, w - 1.1, 0.045, d - 1.1, 0.02).box('rug', 0, 0.035, 0, w - 1.3, 0.05, d - 1.3, 0.02);
  },
  floorlamp(k, w) {
    k.cyl('metal', 0, 0, 0, w * 0.36, 0.08).cyl('metal', 0, 0.08, 0, 0.04, 4.6).cyl('lamp', 0, 4.4, 0, w * 0.48, 1, w * 0.36, 32);
  },
  aquarium(k, w, d) {
    drawers(k, w, d, 0.2, 2, 1, 2);
    k.box('dark', 0, 2.2, 0, w, 0.12, d).box('glass', 0, 2.32, 0, w - 0.05, 1.5, d - 0.05).box('dark', 0, 3.82, 0, w, 0.2, d);
    k.box('fruit2', 0, 2.32, 0, w - 0.15, 0.14, d - 0.15).box('lamp', 0, 3.78, 0, w - 0.4, 0.04, 0.2);
    for (const [x, h] of [[-0.35, 0.9], [-0.22, 0.6], [0.3, 0.8], [0.38, 0.5]]) k.add('leaf', new THREE.ConeGeometry(0.12, h, 7), x * w, 2.45 + h / 2, -d * 0.15);
    for (const [x, y, m] of [[-0.1, 3.1, 'fruit'], [0.12, 2.9, 'fruit2'], [0.2, 3.35, 'fruit']]) k.add(m, new THREE.SphereGeometry(0.1, 12, 8).scale(1.7, 1, 0.5), x * w, y, d * 0.1);
  },
  jaali(k, w, d) {
    k.box('wood', 0, 0, 0, w, 0.25, d).box('wood', 0, 6.75, 0, w, 0.25, d);
    for (const s of [-1, 1]) k.box('wood', s * (w / 2 - 0.1), 0.25, 0, 0.2, 6.5, d);
    const n = Math.max(2, Math.round((w - 0.4) / 0.8)), c = (w - 0.4) / n;
    for (let i = 0; i < n; i++) for (let j = 0; j < Math.round(6.5 / c); j++) {
      const x = -w / 2 + 0.2 + c * (i + 0.5), y = 0.25 + (6.5 / Math.round(6.5 / c)) * (j + 0.5);
      k.add('wood', new THREE.TorusGeometry(c * 0.43, 0.045, 6, 20), x, y, 0).add('wood', new THREE.BoxGeometry(c * 0.5, 0.07, 0.09), x, y, 0, 0, 0, Math.PI / 4).add('wood', new THREE.BoxGeometry(c * 0.5, 0.07, 0.09), x, y, 0, 0, 0, -Math.PI / 4);
    }
  },
  roundtable(k, w) {
    const r = w * 0.32;
    k.cyl('wood', 0, 2.3, 0, r, 0.14, r, 48).cyl('dark', 0, 0.08, 0, 0.18, 2.25).cyl('dark', 0, 0, 0, r * 0.55, 0.1, r * 0.5, 32);
    for (let i = 0; i < 4; i++) {
      const a = (i * Math.PI) / 2;
      k.model('diningChair', Math.sin(a) * w * 0.4, 0, Math.cos(a) * w * 0.4, { width: 1.4, turn: a + Math.PI });
      k.cyl('ceramic', Math.sin(a) * r * 0.65, 2.45, Math.cos(a) * r * 0.65, 0.28, 0.045, 0.4, 32);
    }
    k.model('vase', 0, 2.44, 0, { height: 0.8 });
  },
  crockery(k, w, d) {
    drawers(k, w, d, 0.25, 2.5, 1, Math.max(2, Math.round(w / 1.6)));
    k.box('dark', 0, 0, 0, w - 0.2, 0.25, d - 0.3).box('counter', 0, 2.75, 0, w + 0.05, 0.1, d + 0.05).box('cabinet', 0, 2.85, -d / 2 + 0.06, w, 3.7, 0.08);
    for (const s of [-1, 1]) k.box('cabinet', s * (w / 2 - 0.05), 2.85, -d * 0.12, 0.1, 3.7, d * 0.7);
    k.box('cabinet', 0, 6.55, -d * 0.12, w, 0.12, d * 0.72).box('glass', 0, 2.9, d * 0.22, w - 0.2, 3.6, 0.04).box('lamp', 0, 6.5, -d * 0.2, w - 0.4, 0.04, 0.1);
    for (const y of [3.95, 5.2]) k.box('glass', 0, y, -d * 0.12, w - 0.2, 0.05, d * 0.6);
    for (const y of [2.87, 4.0, 5.25]) for (let x = -w / 2 + 0.45, i = 0; x < w / 2 - 0.3; x += 0.52, i++) k.cyl(i % 3 ? 'ceramic' : 'metal', x, y, -d * 0.12, i % 2 ? 0.17 : 0.11, i % 2 ? 0.2 : 0.42, i % 2 ? 0.2 : 0.13, 20);
  },
  island(k, w, d) {
    k.box('cabinet', 0, 0.3, -0.2, w - 0.2, 2.5, d - 0.7).box('dark', 0, 0, -0.2, w - 0.5, 0.3, d - 1).box('counter', 0, 2.8, 0, w, 0.16, d, 0.02);
    const n = Math.max(2, Math.floor(w / 2));
    for (let i = 0; i < n; i++) MORE.stoolAt(k, -w / 2 + (w / n) * (i + 0.5), d / 2 + 0.35);
    k.cyl('ceramic', -w * 0.2, 2.96, 0, 0.3, 0.25, 0.5, 32);
    for (const [x, z, m] of [[-0.12, 0.1, 'fruit'], [0.12, 0.05, 'fruit2'], [0, -0.14, 'fruit']]) k.add(m, new THREE.SphereGeometry(0.16, 14, 10), -w * 0.2 + x, 3.24, z);
  },
  stoolAt(k, x, z) {
    k.cyl('dark', x, 0, z, 0.55, 0.06, 0.5).cyl('steel', x, 0.06, z, 0.06, 2.1).add('steel', new THREE.TorusGeometry(0.42, 0.03, 8, 28), x, 0.8, z, Math.PI / 2).soft('fabric', x, 2.12, z, 1.2, 0.35, 1.2, { puff: 3.5 });
  },
  stool(k) {
    MORE.stoolAt(k, 0, 0);
  },
  bunk(k, w, d) {
    for (const s of [-1, 1]) for (const e of [-1, 1]) k.box('wood', s * (w / 2 - 0.1), 0, e * (d / 2 - 0.1), 0.22, 6.2, 0.22);
    for (const y of [0.8, 4]) {
      k.box('wood', 0, y, 0, w, 0.35, d - 0.1, 0.02);
      mattress(k, w - 0.35, d - 0.4, y + 0.3, y > 2 ? 'fabric2' : 'throw');
      for (const e of [-1, 1]) k.box('wood', 0, y + 1.1, e * (d / 2 - 0.1), w, 0.3, 0.1);
    }
    for (const y of [5.1, 5.6]) for (const s of [-1, 1]) k.box('wood', s * (w / 2 - 0.1), y, s > 0 ? -0.8 : 0, 0.1, 0.22, s > 0 ? d - 1.8 : d - 0.2);
    for (let y = 0.9; y < 5; y += 0.85) rod(k, 'metal', [w / 2 + 0.05, y, d / 2 - 1.6], [w / 2 + 0.05, y, d / 2 - 0.3], 0.05);
  },
  cot(k, w, d) {
    legs(k, 'wood', w, d, 3.2, 0.16, 0.08);
    k.box('wood', 0, 1.1, 0, w - 0.1, 0.15, d - 0.1);
    k.soft('bedding', 0, 1.22, 0, w - 0.25, 0.4, d - 0.25, { puff: 12 }).soft('fabric2', 0, 1.5, d * 0.15, w - 0.3, 0.25, d * 0.5, { puff: 8, folds: 0.04 });
    for (const y of [1.0, 3.0]) {
      for (const s of [-1, 1]) k.box('wood', s * (w / 2 - 0.08), y, 0, 0.1, 0.16, d - 0.2).box('wood', 0, y, s * (d / 2 - 0.08), w - 0.2, 0.16, 0.1);
    }
    for (let z = -d / 2 + 0.35; z < d / 2 - 0.2; z += 0.3) for (const s of [-1, 1]) k.box('wood', s * (w / 2 - 0.08), 1.1, z, 0.05, 1.95, 0.05);
    for (let x = -w / 2 + 0.35; x < w / 2 - 0.2; x += 0.3) for (const s of [-1, 1]) k.box('wood', x, 1.1, s * (d / 2 - 0.08), 0.05, 1.95, 0.05);
  },
  dresser(k, w, d) {
    drawers(k, w, d, 0.3, 2.1, 2, 2);
    k.box('dark', 0, 0, 0, w - 0.2, 0.3, d - 0.3).box('counter', 0, 2.4, 0, w + 0.04, 0.08, d + 0.02);
    k.box('lamp', 0, 2.68, -d / 2 + 0.03, w * 0.74, 3.44, 0.03).box('mirror', 0, 2.72, -d / 2 + 0.06, w * 0.7, 3.36, 0.04, 0.02);
    for (const [x, h, m] of [[-0.38, 0.35, 'metal'], [-0.3, 0.25, 'ceramic'], [0.36, 0.4, 'fruit2']]) k.cyl(m, x * w, 2.48, 0, 0.09, h, 0.07, 16);
    k.soft('fabric', 0, 0.9, d / 2 + 0.55, 1.5, 0.5, 1.1, { puff: 5 });
    for (const s of [-1, 1]) for (const e of [-1, 1]) k.box('dark', s * 0.55, 0, d / 2 + 0.55 + e * 0.35, 0.08, 0.95, 0.08);
  },
  drawers(k, w, d) {
    k.box('dark', 0, 0, 0, w - 0.2, 0.3, d - 0.3);
    drawers(k, w, d, 0.3, 2.9, 4, w > 3.6 ? 2 : 1);
    k.box('wood', 0, 3.2, 0, w + 0.05, 0.1, d + 0.03);
    k.model('vase', -w * 0.28, 3.3, 0, { height: 0.8 }).model('books', w * 0.2, 3.3, 0, { width: Math.min(1.1, w * 0.4) });
  },
  chair(k, w) {
    k.model('diningChair', 0, 0, 0, { width: w });
  },
  console(k, w, d) {
    k.box('wood', 0, 2.55, 0, w, 0.14, d, 0.02).box('wood', 0, 0.55, 0, w - 0.2, 0.1, d - 0.15, 0.02);
    legs(k, 'dark', w, d, 2.55, 0.1, 0.12);
    k.model('vase', w * 0.3, 2.69, 0, { height: 0.9 }).model('succulent', -w * 0.32, 2.69, 0, { height: 0.5 });
    k.box('wood', 0, 3.6, -d / 2 + 0.03, Math.min(2.6, w * 0.75), 2.7, 0.06, 0.02).box('mirror', 0, 3.68, -d / 2 + 0.08, Math.min(2.45, w * 0.7), 2.54, 0.03, 0.01);
  },
  shoerack(k, w, d) {
    k.box('dark', 0, 0, 0, w - 0.2, 0.2, d - 0.2);
    drawers(k, w, d, 0.2, 3, 3, w > 2.6 ? 2 : 1);
    k.soft('fabric', 0, 3.2, 0, w, 0.25, d, { puff: 12 });
  },
  bathtub(k, w, d) {
    // An open tub: a rim around a hollow.
    const t = 0.25, h = 1.9;
    for (const s of [-1, 1]) k.box('ceramic', s * (w / 2 - t / 2), 0, 0, t, h, d, 0.08).box('ceramic', 0, 0, s * (d / 2 - t / 2), w, h, t, 0.08);
    k.box('ceramic', 0, 0.3, 0, w - 0.3, 0.25, d - 0.3).box('mirror', 0, 1.3, 0, w - 0.5, 0.02, d - 0.5);
    rod(k, 'metal', [0, 1.9, -d / 2 + 0.12], [0, 2.7, -d / 2 + 0.12], 0.05);
    rod(k, 'metal', [0, 2.7, -d / 2 + 0.12], [0, 2.6, -d / 2 + 0.7], 0.05);
  },
  treadmill(k, w, d) {
    k.box('dark', 0, 0.15, 0.2, w - 0.2, 0.45, d - 0.6, 0.06).box('screen', 0, 0.58, 0.3, w - 0.9, 0.05, d - 1);
    for (const s of [-1, 1]) rod(k, 'steel', [s * (w / 2 - 0.2), 0.3, -d / 2 + 0.9], [s * (w / 2 - 0.25), 4.2, -d / 2 + 0.4], 0.09), rod(k, 'dark', [s * (w / 2 - 0.25), 3.5, -d / 2 + 0.5], [s * (w / 2 - 0.25), 3.4, -d / 2 + 2], 0.08);
    k.box('dark', 0, 4, -d / 2 + 0.4, w - 0.4, 0.8, 0.2, 0.05).box('screen', 0, 4.12, -d / 2 + 0.52, w - 1, 0.56, 0.03);
  },
  tulsi(k, w) {
    k.box('feature', 0, 0, 0, w, 0.4, w).box('outside', 0, 0.4, 0, w * 0.72, 1.7, w * 0.72).box('feature', 0, 2.1, 0, w * 0.95, 0.25, w * 0.95).box('outside', 0, 2.35, 0, w * 0.75, 0.45, w * 0.75);
    k.box('metal', 0, 0.8, w * 0.365, w * 0.3, 0.7, 0.03);
    k.model('plantB', 0, 2.55, 0, { height: 1.7 }).model('diya', w * 0.3, 0.4, w * 0.42, { height: 0.35 });
  },
  patio(k, w) {
    k.cyl('dark', 0, 0, 0, 0.7, 0.08).cyl('dark', 0, 0.08, 0, 0.1, 2.2).cyl('wood', 0, 2.2, 0, w * 0.26, 0.12, w * 0.26, 40);
    k.cyl('steel', 0, 2.3, 0, 0.05, 5).add('fabric', new THREE.ConeGeometry(w * 0.6, 1.1, 8), 0, 7.3, 0);
    for (let i = 0; i < 4; i++) {
      const a = (i * Math.PI) / 2 + Math.PI / 4;
      k.model('diningChair', Math.sin(a) * w * 0.42, 0, Math.cos(a) * w * 0.42, { width: 1.4, turn: a + Math.PI });
    }
  },
  scooter(k, w, d) {
    wheel(k, 0, 0.75, d / 2 - 0.8, 0.62, 0.17), wheel(k, 0, 0.75, -d / 2 + 0.8, 0.62, 0.17);
    k.soft('cabinet', 0, 0.9, -d / 2 + 1.35, 1.05, 1.4, 2.5, { puff: 4 }).box('cabinet', 0, 0.75, 0.55, 0.95, 0.22, 2, 0.08).soft('dark', 0, 2.15, -d / 2 + 1.5, 0.85, 0.42, 2.4, { puff: 5 });
    k.soft('cabinet', 0, 0.8, d / 2 - 1.45, 1.15, 2.3, 0.4, { puff: 5, rx: -0.2 }).soft('cabinet', 0, 1.2, d / 2 - 0.8, 0.5, 0.35, 1.5, { puff: 4 });
    rod(k, 'dark', [0, 0.8, d / 2 - 0.8], [0, 3.2, d / 2 - 1.6], 0.09), rod(k, 'dark', [-w / 2 + 0.15, 3.25, d / 2 - 1.7], [w / 2 - 0.15, 3.25, d / 2 - 1.7], 0.06);
    k.soft('cabinet', 0, 2.9, d / 2 - 1.5, 0.8, 0.6, 0.55, { puff: 4 }).add('lamp', new THREE.SphereGeometry(0.2, 14, 10), 0, 3.2, d / 2 - 1.25);
    for (const s of [-1, 1]) rod(k, 'steel', [s * 0.35, 3.3, d / 2 - 1.7], [s * 0.62, 3.95, d / 2 - 1.65], 0.025), k.cyl('mirror', s * 0.62, 3.9, d / 2 - 1.65, 0.16, 0.03);
  },
  bicycle(k, w, d) {
    const f = d / 2 - 1.05, b = -d / 2 + 1.05;
    wheel(k, 0, 1.08, f, 1.0, 0.05), wheel(k, 0, 1.08, b, 1.0, 0.05);
    const seat = [0, 2.5, b + 1], hub = [0, 1, b + 1.45], head = [0, 2.6, f - 0.65];
    for (const [p, q] of [[seat, hub], [hub, head], [seat, head], [hub, [0, 1.08, b]], [seat, [0, 1.08, b]], [head, [0, 1.08, f]]]) rod(k, 'cabinet', p, q, 0.055);
    rod(k, 'steel', seat, [0, 2.95, b + 0.9], 0.04), rod(k, 'steel', head, [0, 3.2, f - 0.8], 0.04), rod(k, 'dark', [-w / 2 + 0.1, 3.2, f - 0.85], [w / 2 - 0.1, 3.2, f - 0.85], 0.045);
    k.soft('dark', 0, 2.9, b + 0.9, 0.45, 0.2, 0.85, { puff: 3 });
    k.add('steel', new THREE.TorusGeometry(0.3, 0.03, 8, 24), 0.08, 1, b + 1.45, 0, Math.PI / 2);
  },
  cylinder(k, w) {
    const r = w / 2 - 0.05;
    k.cyl('fruit', 0, 0, 0, r * 0.8, 0.15).cyl('fruit', 0, 0.15, 0, r, 1.5, r, 28).add('fruit', new THREE.SphereGeometry(r, 28, 10, 0, Math.PI * 2, 0, Math.PI / 2).scale(1, 0.5, 1), 0, 1.65, 0);
    k.cyl('metal', 0, 1.85, 0, 0.09, 0.2).add('fruit', new THREE.TorusGeometry(r * 0.6, 0.05, 8, 28), 0, 2.2, 0, Math.PI / 2);
    for (const s of [-1, 1]) rod(k, 'fruit', [s * r * 0.6, 1.75, 0], [s * r * 0.6, 2.2, 0], 0.04);
  },
  inverter(k, w, d) {
    k.box('dark', 0, 0, 0, w, 0.12, d).box('cabinet2', 0, 0.12, 0, w * 0.92, 1.3, d * 0.85, 0.04).box('ceramic', 0, 1.5, 0, w * 0.75, 0.75, d * 0.75, 0.06).box('screen', 0, 1.85, d * 0.38, w * 0.3, 0.2, 0.02);
    for (const s of [-1, 1]) k.cyl('fruit', s * w * 0.3, 1.42, 0, 0.1, 0.1);
  },
  cooler(k, w, d) {
    k.box('ceramic', 0, 0.3, 0, w, 3.4, d, 0.08).box('dark', 0, 1.5, d / 2 - 0.02, w - 0.35, 1.9, 0.06);
    for (let i = 0; i < 8; i++) k.box('ceramic', 0, 1.58 + i * 0.23, d / 2 + 0.03, w - 0.4, 0.06, 0.05);
    for (const s of [-1, 1]) for (const e of [-1, 1]) k.add('dark', new THREE.SphereGeometry(0.15, 10, 8), s * (w / 2 - 0.25), 0.15, e * (d / 2 - 0.25));
    k.cyl('dark', w * 0.3, 0.85, d / 2, 0.1, 0.04);
  },
  officechair(k) {
    k.model('lounge', 0, 0, 0, { height: 3.2 });
  },
  // Things on the wall: the wall is at -d/2.
  ac(k, w, d) {
    const z = -d / 2 + 0.38;
    k.box('ceramic', 0, 7.4, z, w, 0.95, 0.72, 0.12).box('dark', 0, 7.44, z + 0.2, w - 0.3, 0.05, 0.3).box('lamp', w * 0.36, 7.9, z + 0.36, 0.2, 0.05, 0.02);
  },
  mirror(k, w, d) {
    k.box('metal', 0, 2.2, -d / 2 + 0.12, w, 4.2, 0.16, 0.03).box('mirror', 0, 2.28, -d / 2 + 0.19, w - 0.16, 4.04, 0.05, 0.02);
  },
  clock(k, w, d) {
    const z = -d / 2;
    k.add('wood', new THREE.CylinderGeometry(w / 2, w / 2, 0.12, 40).rotateX(Math.PI / 2), 0, 6.3, z + 0.07).add('ceramic', new THREE.CylinderGeometry(w * 0.44, w * 0.44, 0.03, 40).rotateX(Math.PI / 2), 0, 6.3, z + 0.14);
    k.box('dark', 0, 6.3, z + 0.17, 0.05, w * 0.34, 0.02).box('dark', w * 0.11, 6.28, z + 0.17, w * 0.24, 0.05, 0.02);
    for (let i = 0; i < 12; i++) k.box('dark', Math.sin((i * Math.PI) / 6) * w * 0.38, 6.27 + Math.cos((i * Math.PI) / 6) * w * 0.38, z + 0.165, 0.04, 0.06, 0.02);
  },
  wallshelf(k, w, d) {
    for (const [y, s] of [[4.6, 1], [5.7, 0.7]]) k.box('wood', (w * (1 - s)) / 2, y, -d / 2 + 0.36, w * s, 0.12, 0.72, 0.02);
    k.model('books', -w * 0.2, 4.72, -d / 2 + 0.36, { width: Math.min(1.1, w * 0.4) }).model('succulent', w * 0.3, 4.72, -d / 2 + 0.36, { height: 0.5 }).model('vase', w * 0.15, 5.82, -d / 2 + 0.36, { height: 0.7 });
  },
  geyser(k, w, d) {
    k.cyl('ceramic', 0, 5.9, -d / 2 + 0.62, w * 0.36, 1.7, w * 0.36, 32).cyl('steel', 0, 5.82, -d / 2 + 0.62, w * 0.3, 0.1).cyl('fruit', w * 0.12, 6.05, -d / 2 + 0.62 + w * 0.35, 0.05, 0.05);
    for (const s of [-1, 1]) rod(k, 'steel', [s * 0.2, 5.85, -d / 2 + 0.5], [s * 0.2, 5, -d / 2 + 0.1], 0.035);
  },
  purifier(k, w, d) {
    k.box('ceramic', 0, 4.6, -d / 2 + 0.4, w, 1.7, 0.78, 0.06).box('screen', 0, 5.5, -d / 2 + 0.8, w - 0.2, 0.65, 0.02).box('steel', 0, 4.75, -d / 2 + 0.85, 0.1, 0.14, 0.2);
  },
};

export const MORE_PAINTED = {
  lsofa: ['fabric'], recliner: ['fabric'], diwan: ['fabric'], swing: ['fabric'], charpai: ['fabric2', 'rug'], beanbag: ['fabric'], pouffe: ['fabric'], rug: ['throw', 'fabric2'],
  floorlamp: ['metal'], aquarium: ['cabinet', 'cabinet2'], jaali: ['wood'], roundtable: ['wood', 'diningChair'], crockery: ['cabinet', 'cabinet2'], island: ['cabinet'], stool: ['fabric'],
  bunk: ['wood'], cot: ['wood'], dresser: ['cabinet', 'cabinet2'], drawers: ['cabinet', 'cabinet2'], chair: ['diningChair'], console: ['wood'], shoerack: ['cabinet', 'cabinet2'],
  bathtub: ['ceramic'], tulsi: ['outside'], patio: ['fabric'], scooter: ['cabinet'], bicycle: ['cabinet'], cooler: ['ceramic'], officechair: ['lounge'], mirror: ['metal'], clock: ['wood'], wallshelf: ['wood'],
};

export const MORE_TALL = {
  lsofa: 2.7, recliner: 3.6, diwan: 2.7, swing: 6.6, charpai: 1.8, beanbag: 2.6, pouffe: 1.4, rug: 0.15, floorlamp: 5.5, aquarium: 4.1, jaali: 7, roundtable: 3.4, crockery: 6.8, island: 3.1,
  stool: 2.5, bunk: 6.2, cot: 3.2, dresser: 6.2, drawers: 4.2, chair: 3, console: 6.4, shoerack: 3.5, bathtub: 2.7, treadmill: 4.8, tulsi: 4.3, patio: 7.8, scooter: 4, bicycle: 3.4, cylinder: 2.3,
  inverter: 2.3, cooler: 3.8, officechair: 3.2, ac: 8.4, mirror: 6.4, clock: 7, wallshelf: 6.6, geyser: 7.7, purifier: 6.4,
};
