import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { mergeGeometries, mergeVertices } from 'three/addons/utils/BufferGeometryUtils.js';

const FT = 0.3048;

/**
 * Collects parts in feet, then merges them into one mesh per material (in
 * metres). Models are kept as copies that share geometry.
 */
export class Kit {
  constructor(materials) {
    this.materials = materials;
    this.parts = new Map();
    this.models = [];
    this.base = new THREE.Matrix4();
    this.styles = null; // set to show later parts only in these styles
    this.count = 0;
  }

  /** Later parts are placed relative to this spot. [turn] is quarter turns. */
  at(x, y, z, turn = 0) {
    this.base.makeRotationY((turn * Math.PI) / 2).setPosition(x, y, z);
    return this;
  }

  add(mat, geometry, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0) {
    const g = geometry.index ? geometry.toNonIndexed() : geometry;
    for (const name of Object.keys(g.attributes)) if (!['position', 'normal', 'uv'].includes(name)) g.deleteAttribute(name);
    const { repeat, grain } = this.materials[mat].userData;
    let along = 1;
    if (grain) {
      // Wood grain runs along the longest side of each piece.
      g.computeBoundingBox();
      const s = g.boundingBox.getSize(new THREE.Vector3()).toArray();
      along = s.indexOf(Math.max(...s));
    }
    const own = geometry.userData.ownUV;
    if (!own) photoUV(g, repeat / FT, grain ? along : -1, grain ? ++this.count * 0.37 : 0);
    const local = new THREE.Matrix4().makeRotationFromEuler(new THREE.Euler(rx, ry, rz)).setPosition(x, y, z);
    g.applyMatrix4(local.premultiply(this.base));
    if (!grain && geometry.type === 'BoxGeometry' && !(rx || ry || rz)) photoUV(g, repeat / FT, -1, 0); // big surfaces line up across pieces
    const key = `${mat}|${this.styles ?? ''}`;
    if (!this.parts.has(key)) this.parts.set(key, []);
    this.parts.get(key).push(g);
    return this;
  }

  /** A box whose [y] is its underside. */
  box(mat, x, y, z, w, h, d, round = 0, ry = 0) {
    const g = round > 0
      ? new RoundedBoxGeometry(w, h, d, 2, Math.min(round, w / 2.01, h / 2.01, d / 2.01))
      : new THREE.BoxGeometry(w, h, d);
    return this.add(mat, g, x, y + h / 2, z, 0, ry, 0);
  }

  cyl(mat, x, y, z, r, h, r2 = r, sides = 24) {
    return this.add(mat, new THREE.CylinderGeometry(r2, r, h, sides), x, y + h / 2, z);
  }

  /** A stuffed cushion resting on [y]. */
  soft(mat, x, y, z, w, h, d, { puff = 5, folds = 0, rx = 0, ry = 0, rz = 0 } = {}) {
    return this.add(mat, cushion(w, h, d, puff, folds), x, y + h / 2, z, rx, ry, rz);
  }

  /** A photo-scanned model, [width] feet wide, or life size. */
  model(name, x, y, z, { width, height, turn = 0, tint } = {}) {
    this.models.push({ name, matrix: this.base.clone().multiply(new THREE.Matrix4().makeRotationY(turn).setPosition(x, y, z)), width, height, styles: this.styles, tint });
    return this;
  }

  /** [plain] keeps every model a mesh of its own, for groups that are copied. */
  build(library, plain = false) {
    const group = new THREE.Group();
    for (const [key, list] of this.parts) {
      const [mat, styles] = key.split('|');
      const g = mergeGeometries(list);
      list.forEach((e) => e.dispose());
      g.scale(FT, FT, FT);
      const mesh = new THREE.Mesh(g, this.materials[mat]);
      mesh.castShadow = mat !== 'glass' && mat !== 'lamp';
      mesh.receiveShadow = mat !== 'glass';
      mesh.userData.mat = mat;
      if (styles) mesh.userData.styles = styles.split(',');
      group.add(mesh);
    }
    this.parts.clear();

    // Copies of one model draw together.
    const sets = new Map();
    for (const m of this.models) {
      const key = `${m.name}|${m.styles ?? ''}`;
      if (!sets.has(key)) sets.set(key, []);
      sets.get(key).push(m);
    }
    for (const list of sets.values()) {
      const lib = library[list[0].name];
      // Some scans lie lengthwise: turn those so width runs along the wall.
      const long = lib.size.z > lib.size.x * 1.25, wide = long ? lib.size.z : lib.size.x;
      const spin = new THREE.Matrix4().makeRotationY(long ? Math.PI / 2 : 0);
      for (const part of lib.parts) {
        const place = (m) => {
          const s = m.width ? (m.width * FT) / wide : m.height ? (m.height * FT) / lib.size.y : 1;
          const at = m.matrix.clone(), p = new THREE.Vector3().setFromMatrixPosition(at).multiplyScalar(FT);
          return at.setPosition(p).scale(new THREE.Vector3(s, s, s)).multiply(spin).multiply(part.matrix);
        };
        if (plain) {
          for (const m of list) {
            const mesh = new THREE.Mesh(part.geometry, part.material);
            mesh.applyMatrix4(place(m));
            mesh.castShadow = mesh.receiveShadow = true;
            mesh.userData = { mat: m.name, ...(m.styles && { styles: m.styles }) };
            group.add(mesh);
          }
          continue;
        }
        const mesh = new THREE.InstancedMesh(part.geometry, part.material, list.length);
        list.forEach((m, i) => mesh.setMatrixAt(i, place(m)));
        mesh.castShadow = mesh.receiveShadow = true;
        if (list[0].styles) mesh.userData.styles = list[0].styles;
        mesh.computeBoundingSphere();
        group.add(mesh);
      }
    }
    this.models = [];
    return group;
  }
}

/** Projects photos at true size. [along] is the axis that carries wood grain. */
function photoUV(g, repeat, along, shift) {
  const p = g.attributes.position, n = g.attributes.normal, uv = g.attributes.uv;
  for (let i = 0; i < p.count; i++) {
    const c = [p.getX(i), p.getY(i), p.getZ(i)];
    const m = [Math.abs(n.getX(i)), Math.abs(n.getY(i)), Math.abs(n.getZ(i))];
    const face = m[1] >= m[0] && m[1] >= m[2] ? 1 : m[0] > m[2] ? 0 : 2;
    let [u, v] = face === 1 ? [0, 2] : face === 0 ? [2, 1] : [0, 1];
    if (along >= 0 && along !== face && u === along) [u, v] = [v, u];
    uv.setXY(i, c[u] / repeat + shift, c[v] / repeat + shift * 1.7);
  }
}

/** A rounded, slightly swollen shape: a box pulled towards an ellipsoid. */
export function cushion(w, h, d, puff = 5, folds = 0) {
  const n = folds ? 26 : 12;
  let g = new THREE.BoxGeometry(2, 2, 2, n, Math.max(6, n / 2), n);
  g.deleteAttribute('uv');
  g.deleteAttribute('normal');
  g = mergeVertices(g, 1e-4);
  const p = g.attributes.position;
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), y = p.getY(i), z = p.getZ(i);
    const k = 1 / (Math.abs(x) ** puff + Math.abs(y) ** puff + Math.abs(z) ** puff) ** (1 / puff);
    let ny = y * k;
    if (folds) {
      // Soft creases, as in bedding that has been smoothed by hand.
      const a = x * w * 1.1, b = z * d * 1.1;
      ny += (folds / h) * (Math.sin(a * 1.3 + Math.sin(b * 0.9) * 1.6) * 0.5 + Math.sin(b * 2.1 + a * 0.7) * 0.3 + Math.sin(a * 3.7 - b * 2.3) * 0.16);
    }
    p.setXYZ(i, (x * k * w) / 2, (ny * h) / 2, (z * k * d) / 2);
  }
  g.computeVertexNormals();
  g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(p.count * 2), 2));
  return g;
}

export const sphere = (r, detail = 14) => new THREE.SphereGeometry(r, detail, Math.ceil(detail * 0.7));

/** A hanging curtain with uneven folds that open towards the hem. */
export function curtain(w, h) {
  const g = new THREE.PlaneGeometry(w, h, Math.max(24, Math.round(w * 26)), 6);
  const p = g.attributes.position;
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), down = 0.5 - p.getY(i) / h;
    p.setZ(i, Math.sin(x * 11 + Math.sin(x * 3.1) * 1.4) * (0.1 + down * 0.07) + Math.sin(x * 27) * 0.014);
  }
  g.computeVertexNormals();
  return g;
}
