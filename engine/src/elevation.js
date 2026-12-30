import * as THREE from 'three';

// Ready-made front elevations. They are added to the front of any house, in the
// style's materials and the owner's colours. Feet throughout.

export const ELEVATIONS = [['', 'Simple'], ['frame', 'Grand frame'], ['fins', 'Wood fins'], ['jaali', 'Jaali screen'], ['tower', 'Stone tower'], ['arches', 'Haveli arches'], ['columns', 'Tall columns'], ['bands', 'Light bands']];

const open = (r) => !r || ['parking', 'balcony', 'sitout'].includes(r.type);

/** The front as seen from the road: closed walls with their gaps, and open rooms, of every floor. */
function read(plan) {
  const b = plan.building, front = b.y + b.d;
  return plan.floors.map((f, i) => {
    const room = new Map(f.rooms.map((r) => [r.id, r])), walls = [], rooms = [];
    for (const w of f.walls) {
      if (w.vertical || !open(room.get(w.b)) || open(room.get(w.a)) || w.at < front - 12) continue;
      const gaps = w.openings.map((o) => [w.from + o.from - 0.8, w.from + o.to + 0.8]).sort((p, q) => p[0] - q[0]);
      const blank = [];
      let at = w.from;
      for (const [s, e] of [...gaps, [w.to, w.to]]) {
        if (s - at > 0.7) blank.push([at, s]);
        at = Math.max(at, e);
      }
      walls.push({ x0: w.from, x1: w.to, z: w.at + 0.4, blank, openings: w.openings.map((o) => ({ ...o, from: w.from + o.from, to: w.from + o.to })), covered: !!room.get(w.b) });
    }
    for (const r of f.rooms) if (open(r) && r.type !== 'parking' && !f.rooms.some((o) => o !== r && o.y >= r.y + r.d - 0.1 && o.x < r.x + r.w - 0.5 && o.x + o.w > r.x + 0.5)) rooms.push(r);
    return { y: i * 10, walls, rooms };
  });
}

/** A flat piece cut out of [shape], standing at [z] and [deep] thick towards the road. */
function cutout(k, mat, shape, x, y, z, deep) {
  k.add(mat, new THREE.ExtrudeGeometry(shape, { depth: deep, bevelEnabled: false, curveSegments: 20 }), x, y, z);
}

/** An arcade of round arches between two points. */
function arcade(k, x0, x1, y, z, h) {
  const n = Math.max(1, Math.round((x1 - x0) / 7)), each = (x1 - x0) / n, pier = Math.min(1.1, each * 0.2);
  for (let i = 0; i < n; i++) {
    const s = new THREE.Shape(), l = pier / 2, r = each - pier / 2, half = (r - l) / 2, rise = Math.min(half, 2.6), spring = h - 0.9 - rise;
    s.moveTo(0, 0).lineTo(l, 0).lineTo(l, spring);
    s.absellipse(l + half, spring, half, rise, Math.PI, 0, true);
    s.lineTo(r, 0).lineTo(each, 0).lineTo(each, h).lineTo(0, h).lineTo(0, 0);
    cutout(k, 'outside', s, x0 + i * each, y, z, 0.6);
    // A moulding that follows the arch, and a small base and head for each pier.
    const ring = new THREE.Shape(), R = half + 0.28, H = rise + 0.28;
    ring.absellipse(0, 0, R, H, 0, Math.PI, false);
    ring.absellipse(0, 0, half + 0.02, rise + 0.02, Math.PI, 0, true);
    cutout(k, 'feature', ring, x0 + i * each + l + half, y + spring, z + 0.6, 0.14);
  }
  for (let i = 0; i <= n; i++) {
    const x = x0 + i * each, w = (i % n ? pier : pier / 2) + 0.2, at = i === 0 ? x + w / 2 : i === n ? x - w / 2 : x;
    k.box('feature', at, y + h - 0.95 - Math.min((each - pier) / 2, 2.6), z + 0.32, w, 0.24, 0.84).box('feature', at, y, z + 0.32, w + 0.1, 0.7, 0.88);
  }
}

/** A stone lattice in a frame, the size of the space given. */
function lattice(k, x0, x1, y, h, z, mat, rim) {
  const w = x1 - x0, t = 0.28, nx = Math.max(1, Math.round((w - 2 * t) / 1.1)), ny = Math.max(2, Math.round((h - 2 * t) / 1.1)), cw = (w - 2 * t) / nx, ch = (h - 2 * t) / ny;
  const s = new THREE.Shape([new THREE.Vector2(0, 0), new THREE.Vector2(w, 0), new THREE.Vector2(w, h), new THREE.Vector2(0, h)]);
  // Each cell has an eight-pointed star cut out of it.
  for (let i = 0; i < nx; i++) for (let j = 0; j < ny; j++) {
    const cx = t + (i + 0.5) * cw, cy = t + (j + 0.5) * ch, p = new THREE.Path();
    for (let a = 0; a < 16; a++) {
      const r = a % 2 ? 0.3 : 0.44, q = (-a * Math.PI) / 8;
      p[a ? 'lineTo' : 'moveTo'](cx + Math.cos(q) * r * cw, cy + Math.sin(q) * r * ch);
    }
    p.closePath();
    s.holes.push(p);
  }
  cutout(k, mat, s, x0, y, z, 0.18);
  for (const x of [x0 + t / 2, x1 - t / 2]) k.box(rim, x, y, z + 0.16, t, h, 0.5);
  for (const v of [y, y + h - t]) k.box(rim, (x0 + x1) / 2, v, z + 0.16, w, t, 0.5);
}

/** The stretches that are blank on every floor, from the ground to the roof. */
function blankAll(floors) {
  let out = null;
  for (const f of floors) {
    const now = f.walls.filter((w) => !w.covered).flatMap((w) => w.blank.map(([s, e]) => [s, e, w.z]));
    out = !out ? now : out.flatMap(([s, e, z]) => now.map(([p, q, v]) => [Math.max(s, p), Math.min(e, q), Math.max(z, v)])).filter(([s, e]) => e - s > 0.7);
  }
  return out ?? [];
}

export function buildElevation(k, plan) {
  const kind = plan.elevation;
  if (!kind || plan.kind === 'flat') return;
  const floors = read(plan), b = plan.building, front = b.y + b.d, n = floors.length, top = n * 10;
  // How far things may stand out without leaving the plot by more than a hand.
  const free = plan.plot.outline ? 0.4 : Math.max(0, plan.plot.d - front), deep = Math.min(2.4, 0.8 + free);
  const all = floors.flatMap((f) => f.walls.map((w) => ({ ...w, y: f.y })));
  if (!all.length) return;
  k.at(0, 0, 0);
  const x0 = Math.min(...floors.flatMap((f) => [...f.walls.map((w) => w.x0), ...f.rooms.map((r) => r.x)])), x1 = Math.max(...floors.flatMap((f) => [...f.walls.map((w) => w.x1), ...f.rooms.map((r) => r.x + r.w)]));
  const door = floors[0].walls.flatMap((w) => w.openings.filter((o) => o.kind === 'entrance').map((o) => ({ x: (o.from + o.to) / 2, z: w.z })))[0];

  // Beams over an open terrace tie the front to the house behind it.
  const terraces = n > 1 ? floors[n - 1].rooms.filter((r) => r.type === 'balcony' && r.w >= 8 && r.d >= 8) : [];
  if (kind !== 'arches') for (const r of terraces) {
    const c = Math.max(2, Math.round(r.w / 2.4)), far = r.y + r.d + 0.5;
    for (let i = 0; i <= c; i++) k.box('outside2', r.x + 0.3 + ((r.w - 0.6) * i) / c, top - 0.75, (r.y + far) / 2, 0.24, 0.6, far - r.y);
    k.box('outside', r.x + r.w / 2, top - 0.95, far - 0.1, r.w + 0.4, 0.95, 0.7);
    for (const x of [r.x + 0.35, r.x + r.w - 0.35]) k.box('outside', x, top - 10, far - 0.1, 0.7, 9.2, 0.7);
  }

  if (kind === 'frame') {
    // One bold frame around the whole front, with a second one set across it.
    const t = 1.5, z = front + 0.3 + deep / 2, up = top + 2.7;
    for (const x of [x0 + t / 2 - 0.4, x1 - t / 2 + 0.4]) k.box('outside', x, -0.6, z, t, up + 0.6, deep);
    k.box('outside', (x0 + x1) / 2, up - t, z, x1 - x0 + 0.8, t, deep + 0.02).box('outside2', (x0 + x1) / 2, up - t - 0.08, z, x1 - x0 - 1.4, 0.08, deep - 0.1);
    k.box('lamp', (x0 + x1) / 2, up - t - 0.13, front + 0.55, x1 - x0 - 2, 0.05, 0.14);
    for (const x of [x0 + t - 0.36, x1 - t + 0.36]) k.box('outside2', x, 0, z, 0.08, up - t, deep - 0.1);
    for (const [s, e, v] of blankAll(floors)) if (e - s > 1.4) k.box('feature', (s + e) / 2, 0, v + 0.1, Math.min(e - s - 0.3, 5), top + 0.4, 0.3);
  }

  // The part of an open room that gets a screen: on the ground, away from the door.
  const side = (r, share, i) => {
    const w = Math.max(Math.min(3, r.w - 0.6), r.w * share), right = !i && door && door.x < r.x + r.w / 2;
    return right ? [r.x + r.w - 0.3 - w, r.x + r.w - 0.3] : [r.x + 0.3, r.x + 0.3 + w];
  };

  if (kind === 'fins') {
    floors.forEach((f, i) => {
      if (n > 1 && !i) return;
      const single = n === 1;
      const fins = (s, e, z, y, h) => {
        const c = Math.floor((e - s) / 0.62);
        for (let j = 0; j <= c; j++) k.box('outside2', s + (e - s - c * 0.62) / 2 + j * 0.62, y, z, 0.17, h, 0.62);
        for (const v of [y, y + h - 0.2]) k.box('dark', (s + e) / 2, v, z - 0.1, e - s, 0.2, 0.3);
      };
      for (const w of f.walls) if (!w.covered || single) for (const [s, e] of w.blank) if (e - s > 1.2) fins(s + 0.2, e - 0.2, w.z + 0.35, f.y + 0.1, 9.3);
      for (const r of f.rooms) if (i || single) fins(...side(r, 0.34, i), r.y + r.d + 0.3, f.y + 0.1, i === n - 1 && r.d >= 8 ? 7.6 : 9.3);
    });
    k.box('outside', (x0 + x1) / 2, top + 0.3, front + 0.3 + deep / 2, x1 - x0 + 0.6, 0.7, deep).box('lamp', (x0 + x1) / 2, top + 0.24, front + 0.8, x1 - x0 - 1, 0.06, 0.14);
  }

  if (kind === 'jaali') {
    floors.forEach((f, i) => {
      for (const w of f.walls) if (!w.covered) for (const [s, e] of w.blank) if (e - s > 1.7) {
        const wide = Math.min(e - s - 0.3, 6), mid = (s + e) / 2;
        lattice(k, mid - wide / 2, mid + wide / 2, f.y + 0.6, 8.4, w.z + 0.2, 'feature', 'outside');
        k.box('lamp', mid, f.y + 0.9, w.z + 0.03, wide - 0.8, 7.8, 0.03);
      }
      for (const r of f.rooms) if (i || n === 1) lattice(k, ...side(r, 0.36, i), f.y + 0.1, 8.6, r.y + r.d + 0.25, 'feature', 'outside');
    });
    for (let i = 1; i <= n; i++) k.box('outside', (x0 + x1) / 2, i * 10 - 0.55, front + 0.3 + deep * 0.35, x1 - x0 + 0.5, 0.45, deep * 0.7);
  }

  if (kind === 'tower') {
    // A stone pier taller than the roof, crossed by thin floating slabs.
    const best = blankAll(floors).sort((p, q) => q[1] - q[0] - (p[1] - p[0]))[0], up = top + 5.2;
    const [s, e, z] = best && best[1] - best[0] > 1.5 ? best : door && door.x > (x0 + x1) / 2 ? [x0 - 0.4, x0 + 2.8, front + 0.4] : [x1 - 2.8, x1 + 0.4, front + 0.4];
    const wide = Math.min(e - s, 7), mid = s - x0 < x1 - e ? s + wide / 2 : e - wide / 2;
    k.box('feature', mid, -0.7, z + 0.35, wide, up + 0.7, 1.5).box('outside', mid, up, z + 0.35, wide + 0.5, 0.35, 2);
    k.box('lamp', mid, up - 0.05, z + 1.18, wide, 0.05, 0.12);
    for (let i = 1; i <= n; i++) {
      const from = mid < (x0 + x1) / 2 ? mid : x0 - 0.5, to = mid < (x0 + x1) / 2 ? x1 + 0.5 : mid;
      k.box('outside', (from + to) / 2, i * 10 - 0.5, front + 0.3 + deep / 2, to - from, 0.55, deep).box('outside2', (from + to) / 2, i * 10 - 0.56, front + 0.3 + deep / 2, to - from - 0.2, 0.06, deep - 0.2);
    }
  }

  if (kind === 'arches') {
    floors.forEach((f, i) => {
      for (const r of f.rooms) {
        const terrace = i === n - 1 && r.type === 'balcony' && r.w >= 8 && r.d >= 8;
        if (!terrace && r.w > 3) arcade(k, r.x, r.x + r.w, f.y, r.y + r.d - 0.1, 9.5);
      }
      for (const w of f.walls) for (const o of w.openings) {
        // A blind arch above each window, on a small sill.
        const mid = (o.from + o.to) / 2, half = (o.to - o.from) / 2 + 0.5, rise = Math.min(half, 9.3 - o.head - 0.35), s = new THREE.Shape(), z = w.z - 0.06;
        if (rise < 0.6 || w.covered && o.kind !== 'entrance') continue;
        s.absellipse(0, 0, half, rise, 0, Math.PI, false);
        cutout(k, 'feature', s, mid, f.y + o.head + 0.3, z, 0.2);
        const ring = new THREE.Shape();
        ring.absellipse(0, 0, half + 0.3, rise + 0.3, 0, Math.PI, false);
        ring.absellipse(0, 0, half, rise, Math.PI, 0, true);
        cutout(k, 'outside', ring, mid, f.y + o.head + 0.3, z, 0.5);
        if (o.kind === 'window') k.box('feature', mid, f.y + o.sill - 0.55, z + 0.4, o.to - o.from + 1.2, 0.35, 0.8);
      }
      // Stone brackets under a sloping sun shade.
      const y = f.y + 9.75, spans = [...f.walls.filter((w) => !w.covered).map((w) => [w.x0, w.x1, w.z]), ...f.rooms.filter((r) => i < n - 1 || !terraces.includes(r)).map((r) => [r.x, r.x + r.w, r.y + r.d + 0.4])];
      for (const [x0, x1, z] of spans) {
      const front = z - 0.4, c = Math.max(2, Math.round((x1 - x0) / 3.2));
      k.box('feature', (x0 + x1) / 2, y, front + 0.35 + deep * 0.4, x1 - x0 + 0.8, 0.28, deep * 0.8);
      for (let j = 0; j <= c; j++) k.box('feature', x0 + ((x1 - x0) * j) / c, y - 0.75, front + 0.45, 0.32, 0.75, 0.5).box('feature', x0 + ((x1 - x0) * j) / c, y - 0.36, front + 0.35 + deep * 0.3, 0.28, 0.36, deep * 0.5);
      }
    });
  }

  if (kind === 'columns') {
    const z = front + 0.35 + deep * 0.55, r = Math.min(0.85, Math.max(0.6, deep * 0.3)), spots = [x0 + r + 0.2, x1 - r - 0.2];
    const mid = door ? Math.max(x0 + 6, Math.min(x1 - 6, door.x)) : (x0 + x1) / 2, bay = Math.min(5.2, (x1 - x0) / 5);
    if (x1 - x0 > 16) spots.push(mid - bay, mid + bay);
    for (const x of spots) {
      if (door && Math.abs(x - door.x) < 2.6 && Math.abs(door.z - front) < 6) continue;
      k.box('outside', x, -0.7, z, r * 2.7, 1.1, r * 2.7).cyl('outside', x, 0.4, z, r * 1.2, 0.35, r * 1.08, 32);
      k.cyl('outside', x, 0.75, z, r, top - 2.1, r * 0.86, 32).cyl('outside', x, top - 1.35, z, r * 0.9, 0.4, r * 1.25, 32).box('outside', x, top - 0.95, z, r * 2.7, 0.3, r * 2.7);
    }
    const mitre = front + 0.3 + (deep * 1.15) / 2;
    k.box('outside', (x0 + x1) / 2, top - 0.65, mitre, x1 - x0 + 0.8, 1.2, deep * 1.15).box('feature', (x0 + x1) / 2, top + 0.55, mitre, x1 - x0 + 1.2, 0.3, deep * 1.15 + 0.4);
    // The gable above the entrance.
    const w = Math.min(x1 - x0, bay * 2 + 4), g = new THREE.Shape([new THREE.Vector2(-w / 2, 0), new THREE.Vector2(w / 2, 0), new THREE.Vector2(0, w * 0.24)]), c = Math.max(x0 + w / 2, Math.min(x1 - w / 2, mid));
    cutout(k, 'outside', g, c, top + 0.85, front + 0.3, deep * 0.95);
    const len = Math.hypot(w / 2, w * 0.24) + 0.5, a = Math.atan2(w * 0.24, w / 2);
    for (const s of [-1, 1]) k.add('feature', new THREE.BoxGeometry(len, 0.3, deep * 1.15 + 0.3), c + (s * w) / 4, top + 0.95 + w * 0.12, mitre, 0, 0, -s * a);
    k.add('feature', new THREE.CylinderGeometry(w * 0.06, w * 0.06, 0.12, 32), c, top + 0.85 + w * 0.09, front + 0.32 + deep * 0.95, Math.PI / 2);
  }

  if (kind === 'bands') {
    for (let i = 0; i <= n; i++) {
      const y = i * 10 - (i ? 0.6 : 0.5);
      if (i) k.box('outside', (x0 + x1) / 2, y, front + 0.3 + deep / 2, x1 - x0 + 1, 0.9, deep).box('lamp', (x0 + x1) / 2, y - 0.06, front + 0.25 + deep * 0.8, x1 - x0 + 0.4, 0.06, 0.16).box('outside2', (x0 + x1) / 2, y - 0.03, front + 0.3 + deep * 0.36, x1 - x0 + 0.8, 0.04, deep * 0.68);
      if (i === n) break;
      for (const w of floors[i].walls) for (const [s, e] of w.blank) for (let j = 0; j < 7; j++) k.box(j % 2 ? 'feature' : 'outside2', (s + e) / 2, i * 10 + 0.5 + j * 1.24, w.z + 0.02, e - s - 0.1, j % 2 ? 0.28 : 0.92, j % 2 ? 0.1 : 0.26);
    }
    for (const v of [0.9, 1.6]) k.box('outside2', (x0 + x1) / 2, top + v, front + 0.42, x1 - x0 + 0.6, 0.36, 0.3);
    k.box('outside', x1 + 0.1, -0.6, front + 0.3 + deep / 2, 0.8, top + 1, deep);
  }
}
