// Downloads CC0 assets from polyhaven.com and packs them for offline use.
// Each becomes a small script that sets PACK[name], because a page opened from
// app storage may load scripts but not fetch files. Run: npm run assets
import { existsSync } from 'node:fs';
import { mkdir, readFile, writeFile, rm } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import sharp from 'sharp';
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dedup, flatten, join as joinMeshes, prune, quantize, simplify, weld } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';

const CACHE = 'cache', OUT = '../assets/engine';
const agent = { headers: { 'user-agent': 'home-viewer-build/1.0' } };

// name: [asset, share of triangles to keep, texture size]
const MODELS = {
  armchair: ['modern_arm_chair_01', 1, 512], lounge: ['mid_century_lounge_chair', 1, 512], coffee: ['modern_coffee_table_01', 1, 512],
  plantA: ['potted_plant_01', 0.2, 512], plantB: ['potted_plant_02', 0.25, 512], succulent: ['potted_plant_04', 1, 256],
  fan: ['ceiling_fan', 0.5, 256], diningChair: ['dining_chair_02', 0.35, 512], console: ['modern_wooden_cabinet', 0.4, 512],
  sideTable: ['side_table_01', 1, 512],
  shelves: ['drawer_cabinet', 0.4, 512], pendant: ['modern_ceiling_lamp_01', 1, 256], vase: ['ceramic_vase_01', 1, 256],
  books: ['book_encyclopedia_set_01', 0.03, 512], deskLamp: ['desk_lamp_arm_01', 0.3, 256], diya: ['brass_diya_lantern', 0.6, 256],
  sofaClassic: ['sofa_03', 1, 1024], sofaLuxury: ['sofa_02', 1, 512],
  car: ['covered_car', 0.35, 1024],
};
// name: [asset, texture size, grey the colour so the app can tint it]
const TEXTURES = {
  laminate: ['laminate_floor_02', 1024], parquet: ['herringbone_parquet', 1024], marble: ['marble_01', 1024, true], tiles: ['long_white_tiles', 1024, true],
  granite: ['granite_tile', 1024, true], plaster: ['beige_wall_001', 512, true], stucco: ['white_stucco_02', 1024, true], oak: ['oak_veneer_01', 1024],
  walnut: ['walnut_veneer', 1024], linen: ['rough_linen', 512, true], velvet: ['velour_velvet', 512, true], cotton: ['cotton_jersey', 512, true],
  teddy: ['curly_teddy_natural', 512, true], pavers: ['concrete_pavers_02', 1024, true], asphalt: ['clean_asphalt', 512], grass: ['leafy_grass', 1024],
  roofTiles: ['clay_roof_tiles_02', 1024], stone: ['stacked_stone_wall', 1024, true], brick: ['red_brick_03', 1024], slate: ['stone_tile_wall', 1024, true],
};
const SKY = 'kloofendal_48d_partly_cloudy_puresky';

async function get(url, file) {
  const path = join(CACHE, file);
  if (!existsSync(path)) {
    const r = await fetch(url, agent);
    if (!r.ok) throw new Error(`${r.status} ${url}`);
    await mkdir(dirname(path), { recursive: true });
    await writeFile(path, Buffer.from(await r.arrayBuffer()));
  }
  return path;
}
const listing = async (id) => JSON.parse(await readFile(await get(`https://api.polyhaven.com/files/${id}`, `${id}/files.json`), 'utf8'));
const b64 = (buf) => Buffer.from(buf).toString('base64');
const sizes = [];
async function pack(name, value) {
  const text = `(window.PACK??={})[${JSON.stringify(name)}]=${JSON.stringify(value)};`;
  await writeFile(join(OUT, `${name}.js`), text);
  sizes.push([name, Math.round(text.length / 1024)]);
}

const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
async function model(name, [id, keep, size]) {
  const g = (await listing(id)).gltf['1k'].gltf;
  const path = await get(g.url, `${id}/${id}.gltf`);
  await Promise.all(Object.entries(g.include).map(([rel, f]) => get(f.url, `${id}/${rel}`)));
  const doc = await io.read(path);
  await doc.transform(dedup(), flatten(), joinMeshes(), weld());
  if (keep < 1) await doc.transform(simplify({ simplifier: MeshoptSimplifier, ratio: keep, error: 0.02 }));
  for (const t of doc.getRoot().listTextures()) {
    const img = await sharp(t.getImage()).resize(size, size, { fit: 'inside' }).webp({ quality: 80, alphaQuality: 85 }).toBuffer();
    t.setImage(new Uint8Array(img)).setMimeType('image/webp').setURI('');
  }
  await doc.transform(prune(), quantize());
  doc.createExtension(ALL_EXTENSIONS.find((e) => e.EXTENSION_NAME === 'EXT_texture_webp')).setRequired(true);
  await pack(name, b64(await io.writeBinary(doc)));
}

async function texture(name, [id, size, grey]) {
  const f = await listing(id);
  const pick = (k) => f[k]?.['1k']?.jpg;
  const parts = { map: pick('Diffuse'), normal: pick('nor_gl'), arm: pick('arm') };
  if (!parts.map || !parts.normal || !parts.arm) throw new Error(`${id}: ${Object.keys(f)}`);
  const out = {};
  await Promise.all(Object.entries(parts).map(async ([k, v]) => {
    let img = sharp(await get(v.url, `${id}/${k}.jpg`)).resize(size, size);
    if (k === 'map' && grey) {
      // Lift to a light neutral with its natural variation, ready for tinting.
      const { channels } = await sharp(await get(v.url, `${id}/${k}.jpg`)).greyscale().stats();
      const gain = Math.min(6, 222 / channels[0].mean);
      img = img.greyscale().linear(gain, 0);
    }
    out[k] = b64(await img.webp({ quality: k === 'normal' ? 86 : 78 }).toBuffer());
  }));
  await pack(`t-${name}`, out);
}

async function sky() {
  const f = await listing(SKY);
  const hdr = await get(f.hdri['1k'].hdr.url, `${SKY}/1k.hdr`);
  const jpg = await get(f.tonemapped.url, `${SKY}/sky.jpg`);
  await pack('sky', { hdr: b64(await readFile(hdr)), jpg: b64(await sharp(jpg, { limitInputPixels: false }).resize(4096, 2048).webp({ quality: 80 }).toBuffer()) });
}

/** A cut-out picture of a full tree, whose model is far too heavy for a phone. */
async function tree() {
  const file = await get('https://cdn.polyhaven.com/asset_img/primary/jacaranda_tree.png?height=1024', 'jacaranda_tree/render.png');
  const { data, info } = await sharp(file).trim().resize({ height: 1024 }).webp({ quality: 85 }).toBuffer({ resolveWithObject: true });
  await pack('tree', { image: b64(data), ratio: info.width / info.height });
}

await mkdir(OUT, { recursive: true });
// Names given on the command line limit what is rebuilt.
const only = process.argv.slice(2), wanted = ([name]) => !only.length || only.includes(name);
const jobs = [...Object.entries(MODELS).filter(wanted).map((e) => () => model(...e)), ...Object.entries(TEXTURES).filter(wanted).map((e) => () => texture(...e)), ...(only.length ? [] : [sky, tree])];
const failed = [];
await Promise.all(Array.from({ length: 5 }, async () => {
  for (let j; (j = jobs.shift()); ) await j().catch((e) => failed.push(String(e)));
}));
console.log(sizes.sort((a, b) => b[1] - a[1]).map((e) => e.join(' ')).join(', '), 'total KB', sizes.reduce((s, e) => s + e[1], 0));
if (failed.length) {
  console.error('FAILED', failed.join('\n'));
  process.exit(1);
}
