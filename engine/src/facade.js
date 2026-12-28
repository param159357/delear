import * as THREE from 'three';

// What makes each style's house look different from the street. Feet throughout.

/** A flat four-cornered surface, its photo running along the a-b edge. */
export function panel(k, mat, a, b, c, d) {
  const [A, B, C, D] = [a, b, c, d].map((p) => new THREE.Vector3(...p));
  const n = B.clone().sub(A).cross(D.clone().sub(A)).normalize();
  if (n.lengthSq() < 0.5) n.copy(C).sub(B).cross(D.clone().sub(B)).normalize();
  const flip = n.y < 0;
  if (flip) n.negate();
  const along = B.clone().sub(A).normalize(), up = along.clone().cross(n).normalize(), feet = k.materials[mat].userData.repeat / 0.3048;
  const g = new THREE.BufferGeometry(), pos = [], nor = [], uv = [];
  for (const p of [A, B, C, D]) {
    const v = p.clone().sub(A);
    pos.push(p.x, p.y, p.z);
    nor.push(n.x, n.y, n.z);
    uv.push(v.dot(along) / feet, v.dot(up) / feet);
  }
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(flip ? [0, 2, 1, 0, 3, 2] : [0, 1, 2, 0, 2, 3]);
  g.userData.ownUV = true;
  return k.add(mat, g, 0, 0, 0);
}

/** A round bar between two points. */
function bar(k, mat, a, b, r) {
  const A = new THREE.Vector3(...a), B = new THREE.Vector3(...b), dir = B.clone().sub(A), len = dir.length();
  if (len < 0.05) return;
  const g = new THREE.CylinderGeometry(r, r, len, 10);
  g.applyQuaternion(new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), dir.normalize()));
  k.add(mat, g, (A.x + B.x) / 2, (A.y + B.y) / 2, (A.z + B.z) / 2);
}

export function only(k, styles, draw) {
  k.styles = styles;
  draw();
  k.styles = null;
}

/** Sun shade or surround on the outside of a window; [face] is the wall's outer surface, [out] its direction. */
export function windowTrim(k, mid, w, sill, head, face, out) {
  const h = head - sill;
  only(k, ['traditional'], () => {
    const x0 = mid - w / 2 - 0.6, x1 = mid + w / 2 + 0.6, y = head + 1.05, z = face + out * 1.7;
    panel(k, 'roofTiles', [x0, y - 0.8, z], [x1, y - 0.8, z], [x1, y, face], [x0, y, face]);
    k.box('wood', mid, y - 1, face + out * 1.62, w + 1.2, 0.18, 0.12);
    for (const s of [-1, 1]) k.box('wood', mid + s * (w / 2 + 0.4), y - 1, face + out * 0.8, 0.14, 0.16, 1.6);
    k.box('feature', mid, sill - 0.3, face + out * 0.15, w + 0.6, 0.3, 0.4);
  });
  const surround = (mat, t, deep, top) => {
    for (const s of [-1, 1]) k.box(mat, mid + s * (w / 2 + t / 2), sill - t, face + (out * deep) / 2, t, h + 2 * t, deep);
    k.box(mat, mid, sill - t, face + (out * deep) / 2, w, t, deep).box(mat, mid, head, face + (out * top) / 2, w + 2 * t, t, top);
  };
  only(k, ['modern'], () => surround('dark', 0.16, 0.7, 1.5));
  only(k, ['minimal'], () => surround('outside', 0.22, 0.6, 1.3));
  only(k, ['luxury'], () => {
    surround('counter', 0.36, 0.25, 0.5);
    k.box('counter', mid, head + 0.36, face + out * 0.65, w + 1.5, 0.22, 1.3);
  });
}

/** Cover over the main door. */
export function doorCanopy(k, mid, w, head, face, out) {
  const y = head + 0.45;
  only(k, ['traditional'], () => {
    const x0 = mid - w / 2 - 1.3, x1 = mid + w / 2 + 1.3, z = face + out * 3.2;
    panel(k, 'roofTiles', [x0, y, z], [x1, y, z], [x1, y + 1.5, face], [x0, y + 1.5, face]);
    k.box('wood', mid, y - 0.2, face + out * 3.1, w + 2.6, 0.24, 0.18);
    for (const s of [-1, 1]) bar(k, 'wood', [mid + s * (w / 2 + 1), y - 2.2, face], [mid + s * (w / 2 + 1), y - 0.1, face + out * 2.6], 0.12);
  });
  only(k, ['modern', 'minimal'], () => {
    k.box('dark', mid, y, face + out * 1.7, w + 3, 0.3, 3.4).box('outside2', mid, y - 0.05, face + out * 1.65, w + 2.8, 0.05, 3.1);
    for (const s of [-1, 1]) k.cyl('lamp', mid + s * w * 0.35, y - 0.09, face + out * 1.7, 0.16, 0.05, 0.16, 20);
  });
  only(k, ['luxury'], () => {
    k.box('counter', mid, y, face + out * 1.6, w + 3, 0.5, 3.2).box('metal', mid, y + 0.16, face + out * 3.22, w + 3, 0.12, 0.05);
    for (const s of [-1, 1]) k.cyl('lamp', mid + s * w * 0.35, y - 0.04, face + out * 1.7, 0.16, 0.05, 0.16, 20);
  });
}

/** The stretch of the front, from the ground to the roof, that gets the style's cladding. */
export function featureBay(plan) {
  const front = plan.building.y + plan.building.d, runs = [];
  for (const w of plan.floors[0].walls) if (!w.vertical && w.kind === 'external' && Math.abs(w.at - front) < 0.1) runs.push(w);
  if (!runs.length) return null;
  const main = runs.find((w) => w.openings.some((o) => o.kind === 'entrance')) ?? runs.sort((a, b) => b.to - b.from - (a.to - a.from))[0];
  return [main.from, main.to];
}

/** Roof edge, terrace and the shapes that stand out from the front wall. */
export function buildTop(k, plan) {
  const b = plan.building, n = plan.floors.length, y = n * 10, front = b.y + b.d;
  const cx = b.x + b.w / 2, cz = b.y + b.d / 2, shared = plan.shared ?? [false, false];
  k.at(0, 0, 0).box('concrete', cx, y - 0.5, cz, b.w + 0.7, 0.55, b.d + 0.7);
  const ring = (mat, y0, grow, h, t) => {
    for (const s of [-1, 1]) {
      k.box(mat, cx, y0, cz + s * (b.d / 2 + grow - t / 2), b.w + 2 * grow, h, t);
      k.box(mat, cx + s * (b.w / 2 + grow - t / 2), y0, cz, t, h, b.d + 2 * grow - 2 * t);
    }
  };
  const tank = () => k.cyl('dark', b.x + b.w * 0.3, y, b.y + b.d * 0.18, 1.8, 3.2, 1.8, 28).cyl('dark', b.x + b.w * 0.3, y + 3.2, b.y + b.d * 0.18, 1.8, 0.5, 0.7, 28);

  only(k, ['modern'], () => {
    k.box('outside', cx, y - 0.5, cz, b.w + 3, 0.7, b.d + 3);
    ring('outside', y, 0.3, 2.2, 0.5);
    ring('dark', y + 2.2, 0.36, 0.14, 0.62);
    k.box('lamp', cx, y - 0.56, front + 0.62, b.w, 0.06, 0.12);
    tank();
  });
  only(k, ['minimal'], () => {
    k.box('outside', cx, y - 0.5, cz, b.w + 3, 0.5, b.d + 3).box('outside2', cx, y - 0.55, cz, b.w + 2.8, 0.05, b.d + 2.8);
    ring('outside', y, 0.1, 1.4, 0.4);
    ring('metal', y + 2.6, 0, 0.1, 0.1);
    for (let i = 0; i <= 6; i++) for (const z of [b.y, front]) k.box('metal', b.x + (b.w * i) / 6, y + 1.4, z, 0.08, 1.2, 0.08);
    tank();
  });
  only(k, ['luxury'], () => {
    ring('outside', y, 0.3, 3, 0.5);
    for (const [at, grow, h] of [[-0.75, 0.55, 0.25], [-0.5, 0.95, 0.4], [3, 0.5, 0.2], [3.2, 0.7, 0.18]]) ring('counter', y + at, grow, h, grow + 0.4);
    ring('lamp', y - 0.85, 0.56, 0.1, 0.12);
    for (let f = 1; f < n; f++) ring('counter', f * 10 - 0.6, 0.65, 0.5, 0.65);
    tank();
  });
  only(k, ['traditional'], () => {
    // A hipped clay-tile roof with deep eaves.
    const over = 2.2, x0 = b.x - (shared[0] ? 0.3 : over), x1 = b.x + b.w + (shared[1] ? 0.3 : over), z0 = b.y - over, z1 = front + over;
    const half = Math.min(x1 - x0, z1 - z0) / 2, e = y - 0.35, top = e + half * 0.46;
    const wide = x1 - x0 > z1 - z0, mx = (x0 + x1) / 2, mz = (z0 + z1) / 2;
    const p = wide ? [x0 + half, top, mz] : [mx, top, z0 + half], q = wide ? [x1 - half, top, mz] : [mx, top, z1 - half];
    const [NW, NE, SE, SW] = [[x0, e, z0], [x1, e, z0], [x1, e, z1], [x0, e, z1]];
    if (wide) {
      panel(k, 'roofTiles', SW, SE, q, p), panel(k, 'roofTiles', NE, NW, p, q);
      panel(k, 'roofTiles', SE, NE, q, q), panel(k, 'roofTiles', NW, SW, p, p);
    } else {
      panel(k, 'roofTiles', SE, NE, p, q), panel(k, 'roofTiles', NW, SW, q, p);
      panel(k, 'roofTiles', SW, SE, q, q), panel(k, 'roofTiles', NE, NW, p, p);
    }
    bar(k, 'roofTiles', p, q, 0.3);
    for (const [c, r] of wide ? [[NW, p], [SW, p], [NE, q], [SE, q]] : [[NW, p], [NE, p], [SW, q], [SE, q]]) bar(k, 'roofTiles', c, r, 0.26);
    k.box('ceiling', mx, e - 0.12, mz, x1 - x0 - 0.1, 0.1, z1 - z0 - 0.1);
    for (const z of [z0, z1]) k.box('wood', mx, e - 0.4, z, x1 - x0, 0.45, 0.14);
    for (const x of [x0, x1]) k.box('wood', x, e - 0.4, mz, 0.14, 0.45, z1 - z0);
    // A tiled skirt between storeys.
    for (let f = 1; f < n; f++) {
      const h = f * 10 + 0.1, bx0 = b.x - 0.3, bx1 = b.x + b.w + 0.3;
      panel(k, 'roofTiles', [bx0, h - 0.9, front + 1.8], [bx1, h - 0.9, front + 1.8], [bx1, h, front + 0.2], [bx0, h, front + 0.2]);
      k.box('wood', cx, h - 1.15, front + 1.75, b.w + 0.6, 0.26, 0.14);
    }
  });

  if (n > 1) frameUpper(k, plan, front, y);
}

/** Wraps the most open upper bay in a projecting frame, with a screen beside the balcony. */
function frameUpper(k, plan, front, y) {
  const b = plan.building, rooms = plan.floors[1].rooms.filter((r) => Math.abs(r.y + r.d - front) < 0.1);
  const bay = rooms.find((r) => r.type === 'balcony') ?? rooms.sort((p, q) => q.w - p.w)[0];
  if (!bay) return;
  const x0 = Math.max(bay.x, b.x), x1 = Math.min(bay.x + bay.w, b.x + b.w), mid = (x0 + x1) / 2, w = x1 - x0, lo = 9.3, hi = y - 0.5, open = bay.type === 'balcony';
  const frame = (mat, t, deep) => {
    for (const x of [x0 - t / 2 + 0.2, x1 + t / 2 - 0.2]) k.box(mat, x, lo, front + deep / 2, t, hi - lo, deep);
    k.box(mat, mid, lo, front + deep / 2, w, t, deep).box(mat, mid, hi - t, front + deep / 2, w, t, deep);
  };
  only(k, ['modern'], () => {
    frame('outside', 0.7, 1.4);
    k.box('outside2', mid, hi - 0.76, front + 0.7, w - 0.6, 0.06, 1.3).box('lamp', mid, hi - 0.8, front + 1.1, w - 1, 0.04, 0.1);
  });
  only(k, ['luxury'], () => frame('feature', 1, 0.9));
  if (!open) return;
  const slats = (mat, share, gap, size, deep) => {
    const n = Math.max(3, Math.floor((w * share) / gap));
    for (let i = 0; i < n; i++) k.box(mat, x0 + 0.8 + i * gap, lo + 0.7, front + 0.75, size, hi - lo - 1.4, deep);
  };
  only(k, ['modern'], () => slats('outside2', 0.26, 0.42, 0.16, 0.4));
  only(k, ['minimal'], () => {
    k.box('outside', mid, lo + 0.2, front + 0.6, w, 0.5, 1.2);
    slats('outside2', 0.34, 0.5, 0.14, 0.6);
  });
}
