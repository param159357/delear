import * as THREE from 'three';
import { loadTexture } from './packs.js';

// Paint, tiles and photos that the owner chose for single rooms and pieces.
const FT = 0.3048;

// metres per repeat, roughness, normal strength, laid as tiles with joints, brightness
const LOOKS = {
  plaster: [1.6, 1, 0.5], laminate: [2, 0.75, 0.6], parquet: [2, 0.8, 0.6], marble: [2.4, 0.25, 0, true], granite: [1.2, 0.35, 0, true],
  tiles: [0.9, 0.5, 0.7], slate: [2, 1, 1], brick: [2, 1, 1, false, 2.1], stone: [2, 1, 1], stucco: [2.2, 1, 0.7],
  oak: [1.1, 0.95, 0.6], walnut: [1.1, 0.95, 0.6], pavers: [2.2, 1, 1], linen: [0.6, 1, 1], teddy: [0.7, 1, 1.4],
};

const photos = new Map();

/** Keeps one of the owner's photos, given as a data address. */
export async function addPhoto(id, url) {
  if (photos.has(id)) return;
  const [head, body] = url.split(',');
  const blob = new Blob([Uint8Array.from(atob(body), (c) => c.charCodeAt(0))], { type: head.slice(5, head.indexOf(';')) });
  photos.set(id, await createImageBitmap(blob));
}
export const photo = (id) => photos.get(id);

export function texture(source, color = true) {
  const t = source instanceof HTMLCanvasElement ? new THREE.CanvasTexture(source) : new THREE.Texture(source);
  if (color) t.colorSpace = THREE.SRGBColorSpace;
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.anisotropy = 8;
  t.needsUpdate = true;
  return t;
}

/** Several tiles with joints between them, each cut from another part of the stone. */
function sheet(image, n, whole) {
  const px = 1024 / n, cv = document.createElement('canvas'), g = cv.getContext('2d');
  cv.width = cv.height = 1024;
  for (let i = 0; i < n; i++) for (let j = 0; j < n; j++) {
    if (whole) {
      const side = Math.min(image.width, image.height);
      g.drawImage(image, (image.width - side) / 2, (image.height - side) / 2, side, side, i * px, j * px, px, px);
    } else {
      const s = image.width * 0.42, at = (k) => ((Math.sin((i * 7 + j * 13 + k) * 12.9898) * 43758.5453) % 1 + 1) % 1;
      g.save();
      g.translate((i + 0.5) * px, (j + 0.5) * px);
      g.rotate((Math.floor(at(1) * 4) * Math.PI) / 2);
      g.drawImage(image, at(2) * (image.width - s), at(3) * (image.height - s), s, s, -px / 2, -px / 2, px, px);
      g.restore();
    }
  }
  g.strokeStyle = '#8f8a80';
  g.globalAlpha = 0.75;
  g.lineWidth = Math.max(1.5, px / 130);
  for (let i = 0; i <= n; i++) {
    g.beginPath();
    g.moveTo(i * px, 0);
    g.lineTo(i * px, 1024);
    g.moveTo(0, i * px);
    g.lineTo(1024, i * px);
    g.stroke();
  }
  return texture(cv);
}

const sheets = new Map();
const once = (key, make) => {
  if (!sheets.has(key)) sheets.set(key, make());
  return sheets.get(key);
};

async function surface({ color, tex, photo: id, size = 2 }) {
  const m = new THREE.MeshStandardMaterial({ roughness: 0.3 });
  const image = id && photos.get(id);
  let repeat;
  if (image) {
    const n = 2;
    m.map = once(`p/${id}`, () => sheet(image, n, true));
    repeat = size * n * FT;
  } else {
    const name = LOOKS[tex] ? tex : 'plaster', [every, rough, bump, joints, lift = 1] = LOOKS[name];
    const t = await loadTexture(name);
    if (color) m.color.set(color);
    m.color.multiplyScalar(lift);
    if (joints) {
      m.map = once(`t/${name}`, () => sheet(t.map.image, 4, false));
      m.roughness = rough;
      repeat = size * 4 * FT;
    } else {
      m.map = t.map;
      m.normalMap = t.normal;
      m.normalScale.setScalar(bump);
      m.roughnessMap = t.arm;
      m.roughness = rough;
      repeat = every;
    }
  }
  m.userData = { slot: '#', skip: true, repeat };
  return m;
}

/** Makes the materials for every room that has its own. */
export async function prepareSurfaces(plan, all) {
  const wanted = new Map();
  for (const f of plan.floors) for (const r of f.rooms) for (const s of [r.walls, r.floor]) if (s) wanted.set(`s:${JSON.stringify(s)}`, s);
  await Promise.all([...wanted].map(async ([key, s]) => (all[key] ??= await surface(s))));
}
