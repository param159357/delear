import * as THREE from 'three';
import { Kit } from './kit.js';
import { MORE, MORE_PAINTED, MORE_TALL } from './more.js';
import { photo, texture } from './surfaces.js';

// Every piece is placed in feet around its own centre: back at -z, facing +z.
// Scanned models are used where a free one exists; the rest is built here.
/** Runs [draw] so that its parts only show in some styles. */
function inStyles(k, styles, draw) {
  k.styles = styles;
  draw();
  k.styles = null;
}

const MAKERS = {
  ...MORE,
  sofa(k, w, d) {
    inStyles(k, ['traditional'], () => k.model('sofaClassic', 0, 0, 0, { width: w }));
    inStyles(k, ['luxury'], () => k.model('sofaLuxury', 0, 0, 0, { width: Math.min(w, 6.4) }));
    inStyles(k, ['modern', 'minimal'], () => {
      for (const s of [-1, 1]) for (const t of [-1, 1]) k.cyl('dark', s * (w / 2 - 0.35), 0, t * (d / 2 - 0.35), 0.05, 0.42, 0.07, 12);
      k.box('fabric', 0, 0.4, 0, w - 0.1, 0.5, d - 0.1, 0.12);
      k.soft('fabric', 0, 0.7, -d / 2 + 0.3, w - 0.2, 1.65, 0.6, { puff: 9 });
      for (const s of [-1, 1]) k.soft('fabric', s * (w / 2 - 0.27), 0.5, 0, 0.54, 1.45, d - 0.05, { puff: 9 });
      const seats = w > 6 ? 3 : 2, sw = (w - 1.12) / seats;
      for (let i = 0; i < seats; i++) {
        const x = -w / 2 + 0.56 + sw * (i + 0.5);
        k.soft('fabric', x, 0.86, 0.28, sw - 0.01, 0.55, d - 0.75, { puff: 7 });
        k.soft('fabric', x, 1.28, -d / 2 + 0.82, sw - 0.03, 1.35, 0.62, { puff: 4.5, rx: -0.14 });
      }
      k.soft('fabric2', -w / 2 + 1.2, 1.38, -d / 2 + 1.3, 1.35, 1.3, 0.5, { puff: 3.5, rx: -0.3, ry: 0.25, rz: 0.08 });
      k.soft('throw', w / 2 - 1.25, 1.38, -d / 2 + 1.3, 1.3, 1.25, 0.48, { puff: 3.5, rx: -0.3, ry: -0.2, rz: -0.1 });
    });
  },
  coffee(k, w, d) {
    k.box('rug', 0, 0, -0.3, w + 4, 0.06, d + 3.2, 0.03);
    k.model('coffee', 0, 0.06, 0, { width: w });
    k.model('succulent', w * 0.24, 1.17, 0, { height: 0.62 });
    k.model('books', -w * 0.2, 1.17, 0, { width: 1.1, turn: 0.2 });
  },
  tv(k, w, d) {
    const sw = Math.min(w, 4.8), sh = sw * 0.565;
    // Slatted panel behind the screen.
    k.box('dark', 0, 0.1, -d / 2 - 0.1, w + 1.2, 7.6, 0.06);
    const n = Math.round((w + 1.2) / 0.2);
    for (let i = 0; i < n; i++) k.box('wood', -(w + 1.2) / 2 + ((w + 1.2) / n) * (i + 0.5), 0.1, -d / 2 - 0.04, 0.12, 7.6, 0.12);
    k.model('console', 0, 0, 0.05, { width: w });
    k.box('screen', 0, 2.75, -d / 2 + 0.14, sw, sh, 0.1, 0.02);
    k.model('vase', w * 0.36, w * 0.28, 0, { height: 0.8 });
  },
  armchair(k, w) {
    k.model('armchair', 0, 0, 0, { width: w });
  },
  plant(k, w) {
    k.model(w > 1.35 ? 'plantA' : 'plantB', 0, 0, 0, { width: w * 1.25, turn: w * 7 });
  },
  dining(k, w, d) {
    // The scanned table is 113 x 71 cm; long tables get a built top.
    k.box('wood', 0, 2.32, 0, w, 0.13, d, 0.04);
    for (const s of [-1, 1]) for (const t of [-1, 1]) k.box('wood', s * (w / 2 - 0.25), 0, t * (d / 2 - 0.25), 0.2, 2.32, 0.2, 0.03);
    k.box('wood', 0, 2.05, d / 2 - 0.27, w - 0.6, 0.27, 0.08).box('wood', 0, 2.05, -d / 2 + 0.27, w - 0.6, 0.27, 0.08);
    const seats = w >= 6.5 ? Math.round(w / 2.2) : w >= 4.5 ? 2 : 1;
    for (let i = 0; i < seats; i++) for (const t of [-1, 1]) {
      const x = -w / 2 + (w / seats) * (i + 0.5);
      k.model('diningChair', x, 0, t * (d / 2 + 0.45), { width: 1.45, turn: t > 0 ? Math.PI : 0 });
      k.cyl('ceramic', x, 2.45, t * (d / 2 - 0.62), 0.3, 0.045, 0.44, 36).cyl('ceramic', x, 2.49, t * (d / 2 - 0.62), 0.2, 0.05, 0.3, 32);
    }
    k.model('vase', 0, 2.45, 0, { height: 0.9 });
  },
  bed(k, w, d) {
    const n = w > 4.5 ? 2 : 1;
    k.box('wood', 0, 0.35, 0.12, w + 0.1, 0.6, d - 0.25, 0.04).box('dark', 0, 0, 0.1, w - 0.7, 0.35, d - 1);
    // Upholstered headboard in vertical channels.
    const c = Math.round(w / 0.72);
    for (let i = 0; i < c; i++) k.soft('fabric', -(w + 0.3) / 2 + ((w + 0.3) / c) * (i + 0.5), 0.4, -d / 2 + 0.16, (w + 0.3) / c + 0.01, 3.7, 0.34, { puff: 8 });
    k.soft('bedding', 0, 0.85, 0.2, w - 0.1, 0.85, d - 0.55, { puff: 10 });
    k.soft('bedding', 0, 1.32, 0.95, w + 0.28, 0.62, d - 2.1, { puff: 7, folds: 0.11 });
    k.soft('bedding', 0, 1.0, 0.95, w + 0.24, 0.72, d - 2.2, { puff: 14, folds: 0.03 });
    k.soft('throw', 0, 1.42, d / 2 - 1.45, w + 0.36, 0.62, 1.7, { puff: 7, folds: 0.1 });
    for (let i = 0; i < n; i++) {
      const x = n === 1 ? 0 : (i - 0.5) * (w / 2 + 0.05), pw = n === 1 ? w - 0.9 : w / 2 - 0.3;
      k.soft('bedding', x, 1.5, -d / 2 + 0.95, pw, 0.6, 1.6, { puff: 3.3, rx: 0.75, folds: 0.025 });
      k.soft('bedding', x, 1.55, -d / 2 + 1.35, pw - 0.1, 0.55, 1.5, { puff: 3.3, rx: 0.6, folds: 0.025 });
    }
    k.soft('fabric2', 0, 1.62, -d / 2 + 1.95, 1.7, 1.1, 0.42, { puff: 3.5, rx: -0.5 });
  },
  nightstand(k, w) {
    k.model('sideTable', 0, 0, 0, { width: w });
    const y = w * 1.0;
    k.cyl('metal', 0, y, 0, 0.2, 0.04).cyl('metal', 0, y, 0, 0.025, 0.75).cyl('lamp', 0, y + 0.55, 0, 0.36, 0.55, 0.28);
  },
  wardrobe(k, w, d) {
    k.box('dark', 0, 0, -0.05, w - 0.1, 0.25, d - 0.2).box('cabinet', 0, 0.25, -0.04, w, 7.2, d - 0.1);
    const n = Math.max(2, Math.round(w / 1.6)), dw = w / n;
    for (let i = 0; i < n; i++) {
      const x = -w / 2 + dw * (i + 0.5);
      k.box(i % 2 ? 'cabinet' : 'cabinet2', x, 0.29, d / 2 - 0.05, dw - 0.025, 7.1, 0.07, 0.012);
      k.box('metal', x + (i % 2 ? -1 : 1) * (dw / 2 - 0.14), 2.9, d / 2 + 0.04, 0.04, 1.6, 0.05, 0.015);
    }
  },
  desk(k, w, d) {
    k.box('wood', 0, 2.38, 0, w, 0.11, d, 0.03);
    for (const s of [-1, 1]) for (const t of [-1, 1]) k.box('dark', s * (w / 2 - 0.1), 0, t * (d / 2 - 0.1), 0.1, 2.38, 0.1);
    k.box('cabinet2', w / 2 - 0.75, 1.75, 0, 1.2, 0.6, d - 0.2, 0.015).box('metal', w / 2 - 0.75, 2.02, d / 2 - 0.08, 0.5, 0.04, 0.05);
    k.box('screen', -0.2, 2.95, -d / 2 + 0.4, 1.9, 1.1, 0.06, 0.02).box('steel', -0.2, 2.49, -d / 2 + 0.36, 0.14, 0.6, 0.05).box('steel', -0.2, 2.49, -d / 2 + 0.42, 0.75, 0.03, 0.5, 0.01);
    k.box('steel', -0.2, 2.49, 0.3, 1.35, 0.04, 0.42, 0.015);
    k.model('deskLamp', -w / 2 + 0.55, 2.49, -d / 2 + 0.55, { height: 1.6, turn: 0.6 });
    k.model('lounge', 0, 0, d / 2 + 0.75, { height: 3.2, turn: Math.PI + 0.25 });
  },
  bookshelf(k, w) {
    k.model('shelves', 0, 0, 0, { width: w });
    k.model('books', -w * 0.15, w * 1.08, 0, { width: Math.min(1.5, w * 0.45) });
    k.model('succulent', w * 0.28, w * 1.08, 0, { height: 0.55 });
  },
  counter(k, w, d) {
    k.box('dark', 0, 0, -0.14, w, 0.33, d - 0.35).box('cabinet', 0, 0.33, -0.05, w, 2.4, d - 0.16);
    k.box('counter', 0, 2.74, 0.02, w + 0.02, 0.1, d + 0.06, 0.015);
    k.box('splash', 0, 2.84, -d / 2 + 0.02, w, 2, 0.03);
    const n = Math.max(3, Math.round(w / 1.7)), dw = w / n, up = d * 0.56;
    k.box('cabinet', 0, 4.85, -d / 2 + up / 2, w, 2.4, up - 0.06);
    for (let i = 0; i < n; i++) {
      const x = -w / 2 + dw * (i + 0.5);
      if (i === 1) for (let j = 0; j < 3; j++) k.box('cabinet', x, 0.37 + j * 0.78, d / 2 - 0.09, dw - 0.025, 0.755, 0.06, 0.012).box('metal', x, 0.37 + j * 0.78 + 0.6, d / 2 - 0.03, dw * 0.5, 0.035, 0.05);
      else k.box('cabinet', x, 0.37, d / 2 - 0.09, dw - 0.025, 2.32, 0.06, 0.012).box('metal', x, 2.5, d / 2 - 0.03, dw * 0.5, 0.035, 0.05);
      k.box('cabinet2', x, 4.88, -d / 2 + up, dw - 0.025, 2.34, 0.06, 0.012);
    }
    k.box('lamp', 0, 4.82, -d / 2 + up - 0.15, w - 0.3, 0.03, 0.06);
    const hob = -w / 4, sink = w / 4, hw = Math.min(2.1, w / 3);
    k.box('screen', hob, 2.84, 0.05, hw, 0.03, 1.4, 0.01);
    for (const s of [-1, 1]) {
      k.add('dark', new THREE.TorusGeometry(0.24, 0.025, 8, 28), hob + s * hw * 0.25, 2.93, 0, Math.PI / 2).cyl('steel', hob + s * hw * 0.25, 2.87, 0, 0.14, 0.05);
      k.cyl('dark', hob + s * 0.2, 2.87, 0.62, 0.06, 0.07);
    }
    k.cyl('steel', hob - hw * 0.25, 2.95, 0, 0.33, 0.4, 0.36, 36).cyl('steel', hob - hw * 0.25, 3.35, 0, 0.37, 0.05, 0.3, 36).cyl('dark', hob - hw * 0.25, 3.4, 0, 0.06, 0.08);
    k.box('steel', hob, 4.6, -d / 2 + 0.75, hw, 0.18, 1.45, 0.03);
    k.box('steel', sink, 2.835, 0.08, 1.6, 0.02, 1.2, 0.008).box('dark', sink, 2.84, 0.08, 1.4, 0.02, 1);
    k.cyl('steel', sink, 2.84, -0.62, 0.05, 1.05).add('steel', new THREE.TorusGeometry(0.28, 0.04, 10, 20, Math.PI), sink, 3.89, -0.34, 0, Math.PI / 2, 0);
    k.model('succulent', w / 2 - 0.45, 2.84, -0.4, { height: 0.5 });
  },
  fridge(k, w, d) {
    k.box('steel', 0, 0.1, -0.05, w, 5.9, d - 0.1, 0.06);
    k.box('dark', 0, 2.25, d / 2 - 0.09, w - 0.04, 0.04, 0.04);
    k.box('dark', -w / 2 + 0.28, 0.9, d / 2 + 0.03, 0.07, 1.1, 0.08).box('dark', -w / 2 + 0.28, 2.6, d / 2 + 0.03, 0.07, 1.8, 0.08);
  },
  cabinet(k, w, d) {
    k.box('cabinet', 0, 0.3, 0, w, 6.4, d - 0.05).box('dark', 0, 0, 0, w - 0.2, 0.3, d - 0.3);
    k.box('dark', 0, 0.35, d / 2 - 0.02, 0.02, 6.3, 0.02);
    for (const s of [-1, 1]) k.box('metal', s * 0.16, 3, d / 2 + 0.02, 0.05, 1.1, 0.06);
  },
  wc(k, w, d) {
    k.box('ceramic', 0, 1.2, -d / 2 + 0.3, w, 1.35, 0.6, 0.12);
    k.add('ceramic', new THREE.CylinderGeometry(0.66, 0.42, 1.25, 28).scale(1, 1, 1.2), 0, 0.63, 0.3);
    k.add('ceramic', new THREE.CylinderGeometry(0.72, 0.7, 0.13, 28).scale(1, 1, 1.18), 0, 1.33, 0.3);
    k.cyl('metal', 0, 2.55, -d / 2 + 0.3, 0.1, 0.04);
  },
  shower(k, w, d) {
    k.box('counter', 0, 0, 0, w, 0.14, d);
    k.box('glass', 0, 0.14, d / 2 - 0.04, w, 6.3, 0.05).box('metal', 0, 6.44, d / 2 - 0.04, w, 0.07, 0.08);
    k.cyl('metal', 0, 3.2, -d / 2 + 0.12, 0.04, 3.6).box('metal', 0, 6.75, -d / 2 + 0.6, 0.06, 0.06, 1);
    k.cyl('metal', 0, 6.62, -d / 2 + 1.05, 0.38, 0.06).cyl('metal', 0, 3.2, -d / 2 + 0.15, 0.13, 0.13);
    k.cyl('metal', 0, 0.14, 0, 0.13, 0.02);
  },
  basin(k, w, d) {
    k.box('cabinet', 0, 1.1, -0.05, w, 1.4, d - 0.1, 0.03).box('counter', 0, 2.5, 0, w + 0.05, 0.12, d);
    k.add('ceramic', new THREE.CylinderGeometry(Math.min(w, d) * 0.38, 0.35, 0.4, 28, 1, false), 0, 2.82, 0.08);
    k.cyl('dark', 0, 3.0, 0.08, Math.min(w, d) * 0.3, 0.025).cyl('metal', 0, 2.62, -d / 2 + 0.22, 0.045, 0.85).box('metal', 0, 3.42, -d / 2 + 0.4, 0.06, 0.06, 0.4);
    k.box('lamp', 0, 3.86, -d / 2 + 0.03, w * 0.99, 2.68, 0.02).box('mirror', 0, 3.9, -d / 2 + 0.05, w * 0.95, 2.6, 0.04, 0.015);
    k.cyl('ceramic', w / 2 - 0.22, 2.62, -d / 2 + 0.3, 0.09, 0.5, 0.08).cyl('metal', w / 2 - 0.22, 3.12, -d / 2 + 0.3, 0.03, 0.12);
  },
  mandir(k, w, d) {
    k.box('wood', 0, 0, 0, w, 2.3, d, 0.02).box('wood', 0, 2.3, 0, w + 0.16, 0.1, d + 0.08, 0.02);
    for (const s of [-1, 1]) k.box('cabinet2', (s * w) / 4, 0.12, d / 2, w / 2 - 0.05, 2.05, 0.05, 0.012).cyl('metal', s * 0.12, 1.2, d / 2 + 0.05, 0.035, 0.12);
    for (const s of [-1, 1]) for (const t of [-1, 1]) {
      const x = s * (w / 2 - 0.12), z = t * (d / 2 - 0.12);
      k.cyl('wood', x, 2.4, z, 0.09, 0.16, 0.06).cyl('wood', x, 2.5, z, 0.055, 1.8, 0.055).cyl('wood', x, 4.25, z, 0.06, 0.18, 0.1);
    }
    k.box('counter', 0, 2.4, -d / 2 + 0.05, w - 0.15, 2.05, 0.04).box('wood', 0, 4.43, 0, w + 0.14, 0.14, d + 0.1, 0.02);
    for (let i = 0; i < 4; i++) k.box('wood', 0, 4.57 + i * 0.2, 0, (w - 0.3) * (1 - i * 0.22), 0.2, (d - 0.15) * (1 - i * 0.2), 0.03);
    k.cyl('metal', 0, 5.37, 0, 0.1, 0.12, 0.14).cyl('metal', 0, 5.49, 0, 0.09, 0.28, 0.01);
    k.box('counter', 0, 2.4, -0.15, w * 0.55, 0.22, d * 0.45, 0.02);
    for (const s of [-1, 1]) k.model('diya', s * w * 0.26, 2.4, d * 0.12, { height: 0.75 });
    k.cyl('metal', 0, 2.62, -0.15, 0.2, 0.06, 0.24).cyl('metal', 0, 2.68, -0.15, 0.07, 0.35, 0.13);
  },
  art(k, w, d) {
    const n = w > 3 ? 2 : 1;
    for (let i = 0; i < n; i++) {
      // Our own frame, so the print fits it exactly.
      const x = n === 1 ? 0 : (i - 0.5) * 2.5, z = -d / 2;
      k.box('wood', x, 4.4, z + 0.05, 2.2, 1.55, 0.1).box('skirting', x, 4.46, z + 0.08, 2.08, 1.43, 0.08);
      const g = new THREE.PlaneGeometry(1.72, 1.12);
      g.userData.ownUV = true;
      k.add(`print${i}`, g, x, 5.175, z + 0.13);
    }
  },
  car(k, w, d) {
    k.model('car', 0, 0, 0, { turn: d > w ? Math.PI / 2 : 0 });
  },
  washer(k, w, d) {
    k.box('ceramic', 0, 0.08, 0, w, 2.7, d - 0.1, 0.05).box('dark', 0, 0, 0, w - 0.2, 0.1, d - 0.3);
    k.add('steel', new THREE.TorusGeometry(w * 0.28, 0.07, 12, 32), 0, 1.4, d / 2 - 0.03).add('screen', new THREE.CircleGeometry(w * 0.27, 32), 0, 1.4, d / 2 - 0.03);
    k.box('dark', w * 0.18, 2.38, d / 2 - 0.06, w * 0.4, 0.22, 0.04).cyl('steel', -w * 0.3, 2.78, 0, 0.01, 0.01);
  },
  sink(k, w, d) {
    k.box('cabinet', 0, 0.3, -0.05, w, 2.3, d - 0.15).box('counter', 0, 2.6, 0, w + 0.04, 0.12, d);
    k.box('steel', 0, 2.68, 0.04, w * 0.7, 0.06, d * 0.6, 0.02).box('dark', 0, 2.735, 0.04, w * 0.6, 0.01, d * 0.48);
    k.cyl('steel', 0, 2.72, -d / 2 + 0.2, 0.045, 0.8).box('steel', 0, 3.48, -d / 2 + 0.42, 0.06, 0.06, 0.5);
  },
  bench(k, w, d) {
    for (const s of [-1, 1]) k.box('dark', s * (w / 2 - 0.3), 0, 0, 0.14, 1.35, d - 0.15);
    for (let i = 0; i < 4; i++) k.box('wood', 0, 1.35, -d / 2 + (d / 4) * (i + 0.5), w, 0.12, d / 4 - 0.05, 0.02);
    for (let i = 0; i < 3; i++) k.box('wood', 0, 1.75 + i * 0.42, -d / 2 + 0.06, w, 0.3, 0.08, 0.02);
    for (const s of [-1, 1]) k.box('dark', s * (w / 2 - 0.3), 1.35, -d / 2 + 0.02, 0.14, 1.5, 0.08);
    k.soft('fabric2', -w / 2 + 0.75, 1.46, -d / 2 + 0.5, 1.1, 1.05, 0.38, { puff: 3.5, rx: -0.25, ry: 0.15 });
  },
};

// What takes the colour when the owner paints a piece.
const PAINTED = {
  ...MORE_PAINTED,
  sofa: ['fabric', 'sofaClassic', 'sofaLuxury'], armchair: ['armchair'], bed: ['fabric', 'throw'], wardrobe: ['cabinet', 'cabinet2'],
  cabinet: ['cabinet'], counter: ['cabinet', 'cabinet2'], fridge: ['steel'], tv: ['wood', 'console'], coffee: ['coffee'], dining: ['wood', 'diningChair'],
  nightstand: ['sideTable'], desk: ['wood', 'cabinet2'], bookshelf: ['shelves'], basin: ['cabinet'], sink: ['cabinet'], mandir: ['wood'],
  washer: ['ceramic'], bench: ['wood'], car: ['car'],
};

// Pieces the visitor can walk over or that hug the wall.
export const WALK_OVER = new Set(['shower', 'art', 'rug', 'ac', 'mirror', 'clock', 'wallshelf', 'geyser', 'purifier']);

const TALL = {
  ...MORE_TALL,
  sofa: 2.7, coffee: 1.8, tv: 7.7, armchair: 3, plant: 4, dining: 3.4, bed: 4.1, nightstand: 2.6, wardrobe: 7.5, desk: 4.1, bookshelf: 6, counter: 7.3,
  fridge: 6, cabinet: 6.7, wc: 2.6, shower: 7, basin: 6.6, mandir: 5.8, art: 6, car: 5, washer: 2.8, sink: 3.6, bench: 3,
};
export const tallness = (o) => (o.type === 'photo' ? o.h ?? 3 : TALL[o.type] ?? 3);

const laid = new Map(), built = new Map(), modelPaint = new Map();
const nothing = new Proxy({}, { get: () => ({ userData: { repeat: 1 } }) });

/** The scanned models a piece is made of. */
export function itemModels(o) {
  if (o.type === 'photo') return [];
  const key = `${o.type}|${o.w}|${o.d}`;
  if (!laid.has(key)) {
    const k = new Kit(nothing);
    k.add = () => k; // only the models are of interest
    MAKERS[o.type]?.(k.at(0, 0, 0), o.w, o.d);
    if (o.type === 'dining') k.model('pendant', 0, 0, 0, { height: 1 });
    laid.set(key, [...new Set(k.models.map((m) => m.name))]);
  }
  return laid.get(key);
}

/** One piece around its own centre, in metres. Copies share their shapes. */
export function buildItem(o, materials, library) {
  const key = o.type === 'photo' ? `photo|${o.photo}|${o.w}|${o.d}|${o.h}` : `${o.type}|${o.w}|${o.d}`;
  if (!built.has(key)) {
    let g;
    if (o.type === 'photo') g = photoPiece(o);
    else {
      const k = new Kit(materials);
      MAKERS[o.type]?.(k.at(0, 0, 0), o.w, o.d);
      g = k.build(library, true);
      if (o.type === 'dining') {
        // The lamp above the table goes wherever the table goes.
        const lamp = new Kit(materials).at(0, 0, 0).model('pendant', 0, 6.85, 0, { height: 2.62 }).build(library, true);
        for (const m of [...lamp.children]) {
          m.userData.high = true;
          g.add(m);
        }
      }
    }
    if (!WALK_OVER.has(o.type) && o.type !== 'jaali') g.add(contact(o.w, o.d));
    built.set(key, g);
  }
  const copy = built.get(key).clone();
  if (o.color) {
    for (const m of copy.children) {
      const name = m.userData.mat;
      if (!PAINTED[o.type]?.includes(name)) continue;
      if (materials[name]) m.material = materials.tinted(name, o.color);
      else {
        const id = `${m.material.uuid}${o.color}`;
        if (!modelPaint.has(id)) {
          const p = m.material.clone();
          p.color.set(o.color);
          // The scan's own dye would muddy the new colour, so only its shading stays.
          p.onBeforeCompile = (s) => (s.fragmentShader = s.fragmentShader.replace('#include <map_fragment>', '#include <map_fragment>\n#ifdef USE_MAP\n{ float g = dot(sampledDiffuseColor.rgb, vec3(0.3, 0.6, 0.1)); diffuseColor.rgb = diffuse * clamp(0.55 + g * 1.4, 0.0, 1.3); }\n#endif'));
          p.customProgramCacheKey = () => 'dyed';
          modelPaint.set(id, p);
        }
        m.material = modelPaint.get(id);
      }
    }
  }
  return copy;
}

/** The outline of whatever is not see-through in a picture, in 0..1. */
function outline(image) {
  const n = 160, w = n + 2, cv = document.createElement('canvas');
  cv.width = cv.height = w;
  const g = cv.getContext('2d', { willReadFrequently: true });
  g.drawImage(image, 1, 1, n, n);
  const px = g.getImageData(0, 0, w, w).data;
  // The largest connected shape counts; specks do not.
  const mark = new Int32Array(w * w);
  let best = 0, size = 0;
  for (let i = 0, id = 0; i < w * w; i++) {
    if (mark[i] || px[i * 4 + 3] < 128) continue;
    const queue = [i];
    mark[i] = ++id;
    for (let q = 0; q < queue.length; q++) for (const s of [1, -1, w, -w]) {
      const o = queue[q] + s;
      if (o >= 0 && o < w * w && !mark[o] && px[o * 4 + 3] >= 128) (mark[o] = id), queue.push(o);
    }
    if (queue.length > size) [best, size] = [id, queue.length];
  }
  if (!size) return null;
  const on = (x, y) => mark[y * w + x] === best;
  // Walk around it with the shape always on the right hand side.
  let start = 0;
  while (mark[start] !== best) start++;
  const sx = start % w, sy = (start - sx) / w, DIR = [[1, 0], [0, 1], [-1, 0], [0, -1]];
  const pts = [];
  let x = sx, y = sy, d = 0;
  do {
    pts.push([x, y]);
    x += DIR[d][0];
    y += DIR[d][1];
    // The two pixels ahead of this corner decide the turn.
    const cell = (a) => {
      const [fx, fy] = DIR[d], [rx, ry] = DIR[(d + 1) % 4];
      return on(x + (fx + (a ? rx : -rx) - 1) / 2, y + (fy + (a ? ry : -ry) - 1) / 2);
    };
    if (cell(false)) d = (d + 3) % 4;
    else if (!cell(true)) d = (d + 1) % 4;
  } while ((x !== sx || y !== sy) && pts.length < 4000);
  // Stairs of pixels become straight lines.
  const thin = (l) => {
    if (l.length < 3) return l;
    const [a, b] = [l[0], l.at(-1)], len = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
    let far = 0, at = 0;
    l.forEach((p, i) => {
      const off = a[0] === b[0] && a[1] === b[1] ? Math.hypot(p[0] - a[0], p[1] - a[1]) : Math.abs((b[0] - a[0]) * (a[1] - p[1]) - (a[0] - p[0]) * (b[1] - a[1])) / len;
      if (off > far) [far, at] = [off, i];
    });
    return far > 1.1 ? [...thin(l.slice(0, at + 1)).slice(0, -1), ...thin(l.slice(at))] : [a, b];
  };
  const half = pts.length >> 1, line = [...thin(pts.slice(0, half + 1)).slice(0, -1), ...thin([...pts.slice(half), pts[0]]).slice(0, -1)];
  const color = ([a, b]) => {
    // The colour a little way inside the edge.
    let r = [150, 140, 130];
    for (let s = 3; s >= 1; s--) for (const [dx, dy] of [...DIR, [1, 1], [-1, -1], [1, -1], [-1, 1]]) {
      const cx = Math.round(a + dx * s), cy = Math.round(b + dy * s);
      if (cx >= 0 && cy >= 0 && cx < w && cy < w && on(cx, cy)) return [...px.slice((cy * w + cx) * 4, (cy * w + cx) * 4 + 3)];
    }
    return r;
  };
  return line.map((p) => ({ x: Math.min(1, Math.max(0, (p[0] - 1) / n)), y: Math.min(1, Math.max(0, 1 - (p[1] - 1) / n)), color: color(p) }));
}

/** The owner's own piece: the photo on the front, given depth along its outline. */
function photoPiece({ photo: id, w, d, h = 3 }) {
  const group = new THREE.Group(), image = photo(id), FT = 0.3048;
  const line = image && outline(image);
  if (!line || line.length < 3) {
    const box = new THREE.Mesh(new THREE.BoxGeometry(w * FT, h * FT, d * FT).translate(0, (h * FT) / 2, 0), new THREE.MeshStandardMaterial({ color: '#b9b2a6' }));
    return group.add(box);
  }
  const map = texture(image);
  const skin = new THREE.MeshStandardMaterial({ map, roughness: 0.85, alphaTest: 0.5, side: THREE.DoubleSide });
  const edge = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.9, side: THREE.DoubleSide });
  const X = (p) => (p.x - 0.5) * w * FT, Y = (p) => p.y * h * FT, z = (d / 2) * FT;
  const shape = new THREE.Shape(line.map((p) => new THREE.Vector2(p.x, p.y)));
  for (const s of [1, -1]) {
    const g = new THREE.ShapeGeometry(shape), pos = g.attributes.position;
    for (let i = 0; i < pos.count; i++) pos.setXYZ(i, X({ x: pos.getX(i) }), Y({ y: pos.getY(i) }), s * z);
    g.setAttribute('normal', new THREE.Float32BufferAttribute(Array.from({ length: pos.count }, () => [0, 0, s]).flat(), 3));
    group.add(new THREE.Mesh(g, skin));
  }
  const pos = [], col = [], c = new THREE.Color();
  line.forEach((a, i) => {
    const b = line[(i + 1) % line.length];
    for (const [p, q] of [[a, z], [b, z], [b, -z], [a, z], [b, -z], [a, -z]]) {
      pos.push(X(p), Y(p), q);
      c.setRGB(...p.color.map((v) => (v / 255) * 0.9), THREE.SRGBColorSpace);
      col.push(c.r, c.g, c.b);
    }
  });
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  g.computeVertexNormals();
  group.add(new THREE.Mesh(g, edge));
  for (const m of group.children) m.castShadow = m.receiveShadow = true;
  return group;
}

// Where a piece meets the floor, little light gets in. A soft dark patch says so
// at once, also while the view moves.
let patchMap;
const patches = new Map();
function contact(w, d) {
  if (!patchMap) {
    const n = 64, px = new Uint8Array(n * n * 4);
    for (let i = 0; i < n; i++) for (let j = 0; j < n; j++) {
      const f = (v) => Math.min(1, Math.min(v + 0.5, n - v - 0.5) / 15), e = f(i) * f(j);
      px[(i * n + j) * 4 + 3] = 255 * e * e * (3 - 2 * e);
    }
    patchMap = new THREE.DataTexture(px, n, n);
    patchMap.magFilter = patchMap.minFilter = THREE.LinearFilter;
    patchMap.needsUpdate = true;
    patches.mat = new THREE.MeshBasicMaterial({ map: patchMap, color: '#000000', transparent: true, opacity: 0.42, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2 });
    patches.flat = new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2);
  }
  const m = new THREE.Mesh(patches.flat, patches.mat);
  m.scale.set((w + 0.9) * 0.3048, 1, (d + 0.9) * 0.3048);
  m.position.y = 0.025;
  m.userData.mat = 'contact';
  return m;
}
