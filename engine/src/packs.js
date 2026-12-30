import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { HDRLoader } from 'three/addons/loaders/HDRLoader.js';

// Assets are scripts next to the page: app storage allows those, but not fetch().
const cache = new Map();
const bytes = (b64) => Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));

/** Every asset used so far, for a page that has to carry them along. */
export const usedPacks = () => [...cache.keys()];

function script(name) {
  // A shared home has its assets inside the page itself.
  const inside = document.getElementById(`pack-${name}`);
  if (inside) {
    const s = document.createElement('script');
    s.textContent = inside.textContent;
    inside.remove();
    document.head.append(s);
    s.remove();
    const data = window.PACK[name];
    delete window.PACK[name];
    return Promise.resolve(data);
  }
  return new Promise((done, fail) => {
    const s = document.createElement('script');
    s.src = `${name}.js`;
    s.onload = () => {
      const data = window.PACK[name];
      delete window.PACK[name]; // free the text once decoded
      s.remove();
      done(data);
    };
    s.onerror = () => fail(new Error(`missing asset ${name}`));
    document.head.append(s);
  });
}

const once = (key, make) => {
  if (!cache.has(key)) cache.set(key, make());
  return cache.get(key);
};

async function image(b64, color) {
  const bitmap = await createImageBitmap(new Blob([bytes(b64)], { type: 'image/webp' }), { imageOrientation: 'flipY', colorSpaceConversion: 'none' });
  const t = new THREE.Texture(bitmap);
  t.flipY = false;
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.anisotropy = 8;
  if (color) t.colorSpace = THREE.SRGBColorSpace;
  t.needsUpdate = true;
  return t;
}

/** { map, normal, arm } for one material. */
export const loadTexture = (name) => once(`t-${name}`, async () => {
  const d = await script(`t-${name}`);
  const [map, normal, arm] = await Promise.all([image(d.map, true), image(d.normal), image(d.arm)]);
  return { map, normal, arm };
});

/** A model standing on y = 0, centred, in metres, with its size. */
export const loadModel = (name) => once(name, async () => {
  const data = await script(name);
  const { scene } = await new GLTFLoader().parseAsync(bytes(data).buffer, '');
  scene.updateMatrixWorld(true);
  const box = new THREE.Box3().setFromObject(scene, true), c = box.getCenter(new THREE.Vector3());
  const shift = new THREE.Matrix4().makeTranslation(-c.x, -box.min.y, -c.z);
  const parts = [];
  scene.traverse((o) => {
    if (!o.isMesh) return;
    o.material.envMapIntensity = 1;
    if (name === 'car') o.material.color.setScalar(4); // a light grey cover instead of black
    if (o.material.map) o.material.map.anisotropy = 4;
    if (o.material.transparent || o.material.alphaTest > 0) {
      // Leaves: cut out instead of blending, so they sort and cast shadows.
      Object.assign(o.material, { transparent: false, alphaTest: 0.45, side: THREE.DoubleSide, depthWrite: true });
    }
    parts.push({ geometry: o.geometry, material: o.material, matrix: shift.clone().multiply(o.matrixWorld) });
  });
  return { parts, size: box.getSize(new THREE.Vector3()) };
});

export const loadSky = () => once('sky', async () => {
  const d = await script('sky');
  const hdr = new HDRLoader().setDataType(THREE.FloatType).parse(bytes(d.hdr).buffer);
  // Cameras balance out most of the blue in skylight; so does this.
  for (let i = 0, p = hdr.data; i < p.length; i += 4) {
    const grey = p[i] * 0.21 + p[i + 1] * 0.72 + p[i + 2] * 0.07;
    for (let c = 0; c < 3; c++) p[i + c] = Math.min(60, grey + (p[i + c] - grey) * 0.55);
  }
  const light = new THREE.DataTexture(hdr.data, hdr.width, hdr.height, THREE.RGBAFormat, hdr.type);
  Object.assign(light, { mapping: THREE.EquirectangularReflectionMapping, minFilter: THREE.LinearFilter, magFilter: THREE.LinearFilter, flipY: true, needsUpdate: true });
  const view = await image(d.jpg, true);
  view.mapping = THREE.EquirectangularReflectionMapping;
  return { light, view };
});
