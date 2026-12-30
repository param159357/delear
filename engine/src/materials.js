import * as THREE from 'three';
import { loadTexture } from './packs.js';

// Colours tint light-grey photo textures. Woods and floors keep their own colour.
export const STYLES = {
  modern: {
    wall: '#f4f2ee', accent: '#8d9a95', floorWood: '#ffffff', floorTile: '#e9e4da', bathTile: '#e4e6e4', bathFloor: '#8b8f90', wood: '#e6dccf', dark: '#26292b',
    fabric: '#8d8f8c', fabric2: '#b98a3c', bedding: '#efece5', throw: '#3f555c', curtain: '#d9d4c9', rug: '#cbc3b4',
    cabinet: '#e8e5de', cabinet2: '#e6dccf', counter: '#e4e2de', metal: '#b9bbbd', outside: '#f3f1ec', outside2: '#d8c6b0', feature: '#85817b',
    tex: { feature: 'slate', floorWood: 'laminate', wood: 'oak', cabinet2: 'oak', fabric: 'linen' }, sofa: 'soft',
  },
  traditional: {
    wall: '#f3e7d0', accent: '#a9603c', floorWood: '#d8a87c', floorTile: '#e6d3b3', bathTile: '#e8dcc6', bathFloor: '#8d6f55', wood: '#c08a62', dark: '#33211a',
    fabric: '#8e3b2c', fabric2: '#c08a2c', bedding: '#f3e8d2', throw: '#7b2f33', curtain: '#b9803a', rug: '#8c4234',
    cabinet: '#b37c56', cabinet2: '#b37c56', counter: '#5a534e', metal: '#a98245', outside: '#f3e2c4', outside2: '#c98a62', feature: '#ffffff',
    lift: { feature: 2.1 }, tex: { feature: 'brick', floorWood: 'parquet', wood: 'walnut', cabinet: 'walnut', cabinet2: 'walnut', fabric: 'velvet' }, sofa: 'sofaClassic',
  },
  minimal: {
    wall: '#f8f7f4', accent: '#d6cfc3', floorWood: '#fff6e8', floorTile: '#f1eee8', bathTile: '#f2f2ef', bathFloor: '#b9b7b1', wood: '#fff1dc', dark: '#4a4845',
    fabric: '#cfc8bb', fabric2: '#9aa38f', bedding: '#f7f5f0', throw: '#b8ae9d', curtain: '#ece8df', rug: '#ddd6c9',
    cabinet: '#f2efe9', cabinet2: '#fff1dc', counter: '#e9e6e0', metal: '#a9aaa8', outside: '#f7f5f0', outside2: '#d9cbb8', feature: '#d9cbb8',
    tex: { feature: 'oak', floorWood: 'laminate', wood: 'oak', cabinet2: 'oak', fabric: 'teddy' }, sofa: 'soft',
  },
  luxury: {
    wall: '#e7dfd2', accent: '#27463d', floorWood: '#b98f6b', floorTile: '#f0ebe2', bathTile: '#d9d2c6', bathFloor: '#4a4a4a', wood: '#8d644a', dark: '#191817',
    fabric: '#274d43', fabric2: '#b18b45', bedding: '#f1eade', throw: '#27463d', curtain: '#a38d6d', rug: '#cbbda3',
    cabinet: '#2d3331', cabinet2: '#8d644a', counter: '#f2eee7', metal: '#c39c50', outside: '#ece3d3', outside2: '#a5846c', feature: '#d9c6a6',
    tex: { feature: 'stone', floorWood: 'parquet', wood: 'walnut', cabinet2: 'walnut', fabric: 'velvet' }, sofa: 'sofaLuxury',
  },
};

// slot or fixed colour, photo texture, metres per repeat, roughness, metalness, normal strength, extra
const DEFS = {
  wall: ['wall', 'plaster', 1.6, 1, 0, 0.5], accent: ['accent', 'plaster', 1.6, 1, 0, 0.5],
  floorWood: ['floorWood', 'laminate', 2, 0.75, 0, 0.6], floorTile: ['floorTile', 'marble', 2.4, 0.2, 0, 0.1],
  bathTile: ['bathTile', 'marble', 2.4, 0.22, 0, 0.1], splash: ['bathTile', 'tiles', 0.9, 0.5, 0, 0.7], bathFloor: ['bathFloor', 'granite', 1.2, 0.8, 0, 0.6],
  skirting: ['#f4f2ed', null, 1, 0.45, 0, 0], ceiling: ['#fbfaf7', 'plaster', 2, 1, 0, 0.2],
  wood: ['wood', 'oak', 1.1, 0.95, 0, 0.6, { grain: true }], dark: ['dark', null, 1, 0.42, 0.25, 0],
  fabric: ['fabric', 'linen', 0.42, 1, 0, 1], fabric2: ['fabric2', 'linen', 0.42, 1, 0, 1],
  bedding: ['bedding', 'linen', 0.35, 1, 0, 1], throw: ['throw', 'linen', 0.5, 1, 0, 1.2],
  rug: ['rug', 'teddy', 0.7, 1, 0, 1.4], curtain: ['curtain', 'linen', 0.5, 1, 0, 0.7, { side: THREE.DoubleSide }],
  cabinet: ['cabinet', null, 1.1, 0.38, 0, 0.5, { grain: true }], cabinet2: ['cabinet2', 'oak', 1.1, 0.9, 0, 0.5, { grain: true }],
  counter: ['counter', 'marble', 2.4, 0.3, 0, 0.08], metal: ['metal', null, 1, 0.26, 1, 0], steel: ['#c4c8ca', null, 1, 0.34, 1, 0],
  ceramic: ['#f7f7f5', null, 1, 0.12, 0, 0], mirror: ['#e8ecec', null, 1, 0.03, 1, 0], screen: ['#08090b', null, 1, 0.12, 0, 0],
  leaf: ['#4c6d3a', null, 1, 0.85, 0, 0], fruit: ['#b8482f', null, 1, 0.45, 0, 0], fruit2: ['#c99a2e', null, 1, 0.5, 0, 0],
  outside: ['outside', 'stucco', 2.2, 1, 0, 0.7], outside2: ['outside2', 'walnut', 1.6, 1, 0, 0.6, { grain: true }],
  feature: ['feature', 'slate', 2, 1, 0, 1], roofTiles: ['#ffffff', 'roofTiles', 2, 1, 0, 1],
  concrete: ['#b5b1a8', 'plaster', 2, 1, 0, 1], paving: ['#cfc3b2', 'pavers', 2.2, 1, 0, 1], grass: ['#93b07a', 'grass', 3.1, 1, 0, 1],
  cap: ['#4a535c', null, 1, 0.9, 0, 0],
  road: ['#b9b9b9', 'asphalt', 3, 1, 0, 1], line: ['#e9e6da', null, 1, 0.8, 0, 0],
  lamp: ['#fffaf2', null, 1, 0.6, 0, 0, { emissive: new THREE.Color('#ffeed8') }],
  bark: ['#6b5644', 'plaster', 1, 1, 0, 1],
  pane: ['#54646c', null, 1, 0.08, 0.25, 0],
  glass: ['#dfeaea', null, 1, 0.03, 0, 0, { transparent: true, opacity: 0.14, depthWrite: false }],
};

export function createMaterials() {
  const all = {};
  for (const [key, [slot, tex, repeat, roughness, metalness, bump, extra]] of Object.entries(DEFS)) {
    const { grain, ...props } = extra ?? {};
    const m = new THREE.MeshStandardMaterial({ roughness, metalness, ...props });
    m.normalScale.setScalar(bump);
    m.userData = { slot, tex, repeat, grain, roughness };
    if (slot[0] === '#') m.color.set(slot);
    all[key] = m;
  }
  // The hidden cove lights wash over the ceiling.
  all.ceiling.emissive.set('#fff4e6');
  all.ceiling.emissiveIntensity = 0.07;
  // Lawns and roads are never one even colour: slow changes in tone hide the repeats.
  for (const [name, much] of [['grass', 0.5], ['road', 0.28], ['paving', 0.3], ['outside', 0.1]]) {
    all[name].onBeforeCompile = (s) => {
      s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vSpot;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvSpot = (modelMatrix * vec4(position, 1.0)).xyz;');
      s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
varying vec3 vSpot;
float dot3(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float cloud(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(dot3(i), dot3(i + vec2(1, 0)), f.x), mix(dot3(i + vec2(0, 1)), dot3(i + vec2(1, 1)), f.x), f.y); }`)
        .replace('#include <color_fragment>', `#include <color_fragment>
{ vec2 q = vSpot.xz + vSpot.y * 0.8; float c = cloud(q * 0.35) * 0.5 + cloud(q * 1.3) * 0.3 + cloud(q * 0.06) * 0.7 - 0.75; diffuseColor.rgb *= 1.0 + c * ${much.toFixed(2)}; }`);
    };
    all[name].customProgramCacheKey = () => `spots${much}`;
  }
  for (const [name, tones] of [['leaves', ['#223819', '#31501f', '#3f6227', '#577a34']], ['leaves2', ['#293c17', '#3e5620', '#526c2a', '#70853c']]]) {
    const m = (all[name] = new THREE.MeshStandardMaterial({ map: foliage(tones), alphaTest: 0.42, side: THREE.DoubleSide, roughness: 0.75 }));
    m.userData = { slot: '#', skip: true, repeat: 1 };
    // Both sides of a card are lit as part of the crown.
    m.onBeforeCompile = (s) => (s.fragmentShader = s.fragmentShader.replace('#include <normal_fragment_begin>', THREE.ShaderChunk.normal_fragment_begin.replace(/gl_FrontFacing \? 1\.0 : ?-\s?1\.0/, '1.0')));
    m.customProgramCacheKey = () => 'leaves';
  }
  // Prints for the picture frames, drawn here so they carry no licence.
  for (const [i, tones] of [['#efe7da', '#c98f5f', '#3f5a63', '#dcb980'], ['#ebe6dc', '#7d8f7f', '#b56a4b', '#2f3f47']].entries()) {
    all[`print${i}`] = new THREE.MeshStandardMaterial({ map: print(tones, i), roughness: 0.8 });
    all[`print${i}`].userData = { slot: '#', skip: true, repeat: 1 };
  }
  /** Loads the photos a style needs, then swaps them in together. */
  const apply = async (name) => {
    const style = STYLES[name] ?? STYLES.modern;
    const list = Object.entries(all).filter(([, m]) => !m.userData.skip).map(([key, m]) => ((k) => [m, k in style.tex ? style.tex[k] : m.userData.tex])(m.userData.like ?? key));
    const maps = await Promise.all(list.map(([, tex]) => (tex ? loadTexture(tex) : null)));
    list.forEach(([m, tex], i) => {
      const t = maps[i];
      m.map = t?.map ?? null;
      m.normalMap = t && m.normalScale.x ? t.normal : null;
      m.roughnessMap = t?.arm ?? null;
      m.roughness = tex === m.userData.tex ? m.userData.roughness : t ? 0.95 : m.userData.roughness;
      if (style[m.userData.slot]) m.color.set(style[m.userData.slot]).multiplyScalar(style.lift?.[m.userData.slot] ?? 1);
      m.needsUpdate = true;
    });
  };
  /** The same material in the owner's colour. It follows the style in all else. */
  const tinted = (like, color) => {
    const key = `c:${like}:${color}`;
    if (!all[key]) {
      const m = (all[key] = all[like].clone());
      m.onBeforeCompile = all[like].onBeforeCompile;
      m.customProgramCacheKey = all[like].customProgramCacheKey;
      m.userData = { ...all[like].userData, slot: '#', like };
      m.color.set(color);
    }
    return all[key];
  };
  Object.defineProperty(all, 'tinted', { value: tinted });
  return { all, apply };
}

/** Four sprays of leaves in one picture, from shaded to sunlit. */
function foliage(tones) {
  const cv = document.createElement('canvas'), g = cv.getContext('2d'), n = 256;
  cv.width = cv.height = n * 2;
  let s = 11;
  const r = () => (s = (s * 9301 + 49297) % 233280) / 233280;
  tones.forEach((tone, q) => {
    const x0 = (q % 2) * n, y0 = q > 1 ? 0 : n, base = new THREE.Color(tone);
    for (let i = 0; i < 62; i++) {
      const t = r() * 6.283, out = Math.sqrt(r()) * n * 0.37, long = n * (0.1 + r() * 0.055), c = base.clone().offsetHSL((r() - 0.5) * 0.035, (r() - 0.5) * 0.1, (r() - 0.5) * 0.09);
      g.save();
      g.translate(x0 + n / 2 + Math.cos(t) * out, y0 + n / 2 + Math.sin(t) * out);
      g.rotate(t + (r() - 0.5) * 1.6);
      g.fillStyle = `#${c.getHexString()}`;
      g.beginPath();
      g.moveTo(-long * 0.8, 0);
      g.quadraticCurveTo(0, -long * 0.46, long * 0.85, 0);
      g.quadraticCurveTo(0, long * 0.46, -long * 0.8, 0);
      g.fill();
      g.strokeStyle = 'rgba(225,235,170,.28)';
      g.lineWidth = 1.4;
      g.beginPath();
      g.moveTo(-long * 0.7, 0);
      g.lineTo(long * 0.7, 0);
      g.stroke();
      g.restore();
    }
  });
  // Clear pixels take the leaf colour too, or the edges would turn dark from afar.
  const im = g.getImageData(0, 0, n * 2, n * 2), at = im.data;
  for (let y = 0; y < n * 2; y++) for (let x = 0; x < n * 2; x++) {
    const i = (y * n * 2 + x) * 4;
    if (at[i + 3] > 250) continue;
    const c = new THREE.Color(tones[(x >= n ? 1 : 0) + (y < n ? 2 : 0)]);
    const [cr, cg, cb] = [c.r, c.g, c.b].map((v) => Math.round(255 * (v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055)));
    if (at[i + 3] < 128) (at[i] = cr), (at[i + 1] = cg), (at[i + 2] = cb);
  }
  const t = new THREE.DataTexture(new Uint8Array(at.buffer), n * 2, n * 2);
  Object.assign(t, { colorSpace: THREE.SRGBColorSpace, flipY: true, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter, magFilter: THREE.LinearFilter, anisotropy: 4, needsUpdate: true });
  return t;
}

/** A calm abstract picture of hills and a sun. */
function print([paper, a, b, c], seed) {
  const cv = document.createElement('canvas'), g = cv.getContext('2d');
  cv.width = 384;
  cv.height = 256;
  g.fillStyle = paper;
  g.fillRect(0, 0, 384, 256);
  g.fillStyle = c;
  g.beginPath();
  g.arc(seed ? 120 : 262, 92, 40, 0, 7);
  g.fill();
  [[a, 138, 26, 0.013], [b, 176, 20, 0.018], [c, 214, 13, 0.024]].forEach(([tone, y, high, rate], i) => {
    g.fillStyle = tone;
    g.beginPath();
    g.moveTo(0, 256);
    for (let x = 0; x <= 384; x += 4) g.lineTo(x, y + Math.sin(x * rate + i * 2 + seed * 3) * high);
    g.lineTo(384, 256);
    g.fill();
  });
  const t = new THREE.CanvasTexture(cv);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}
