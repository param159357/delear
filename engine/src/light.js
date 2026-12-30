import * as THREE from 'three';
import { Pass, FullScreenQuad } from 'three/addons/postprocessing/Pass.js';
import { LightProbeGridWebGL } from 'three/addons/lighting/LightProbeGridWebGL.js';

const FT = 0.3048, C = THREE.ShaderChunk;

/** Changes one piece of a three.js shader, and says so if an update moved it. */
function patch(chunk, from, to) {
  if (!C[chunk].includes(from)) throw new Error(`shader ${chunk} has changed`);
  C[chunk] = C[chunk].replace(from, () => to);
}

// Inside a room, light comes from a grid of points that each know what they see,
// so a wall by the window is brighter than a far corner. Past the walls it fades
// into the plain light used elsewhere. Reflections are bent to fit the room's
// box, so a window shows up in the floor where it would in life.
export function patchShaders() {
  C.common += `
#ifdef STANDARD
vec3 roomSpot = vec3( 0.0 ), roomLow = vec3( 0.0 ), roomHigh = vec3( 0.0 );
float roomShare = 0.0, gridShare = 0.0;
vec3 bendToRoom( vec3 dir ) {
	if ( roomShare < 0.01 ) return dir;
	vec3 inv = 1.0 / ( dir + vec3( equal( dir, vec3( 0.0 ) ) ) * 1e-5 );
	vec3 far = max( ( roomHigh - roomSpot ) * inv, ( roomLow - roomSpot ) * inv );
	vec3 hit = roomSpot + dir * max( min( far.x, min( far.y, far.z ) ), 0.0 );
	vec3 eye = vec3( ( roomLow.x + roomHigh.x ) * 0.5, roomLow.y + 1.524, ( roomLow.z + roomHigh.z ) * 0.5 );
	return normalize( mix( dir, hit - eye, roomShare ) );
}
#endif
`;
  // The spot lights stand for light from the windows. The reflections already
  // show the windows, so these lights must not add bright spots of their own.
  patch('lights_fragment_begin', '	SpotLight spotLight;', '	vec3 glint = reflectedLight.directSpecular;\n	SpotLight spotLight;');
  patch('lights_fragment_begin', '#endif\n#if ( NUM_SUN_LIGHTS > 0 )', '	reflectedLight.directSpecular = glint;\n#endif\n#if ( NUM_SUN_LIGHTS > 0 )');
  const begin = C.lights_fragment_begin, a = begin.indexOf('int probeGrid = - 1;'), b = begin.indexOf('#endif', a);
  if (a < 0 || b < 0) throw new Error('shader lights_fragment_begin has changed');
  C.lights_fragment_begin = `${begin.slice(0, a)}
		roomSpot = probeWorldPos;
		roomLow = probesMin[ 0 ];
		roomHigh = probesMax[ 0 ];
		roomShare = 1.0 - smoothstep( 0.0, 1.2, length( max( max( roomLow - roomSpot, roomSpot - roomHigh ), vec3( 0.0 ) ) ) );
		gridShare = roomShare * probesIntensity[ 0 ];
		if ( gridShare > 0.0 ) irradiance += getLightProbeGridIrradiance( probesSH[ 0 ], probesMin[ 0 ], probesMax[ 0 ], probesResolution[ 0 ], probeWorldPos, probeWorldNormal ) * gridShare;
	${begin.slice(b)}`;
  patch('lights_fragment_maps', 'irradiance += getIBLIrradiance( geometryNormal );', 'irradiance += getIBLIrradiance( geometryNormal ) * ( 1.0 - gridShare );');
  patch('envmap_physical_pars_fragment', 'reflectVec = transformDirectionByInverseViewMatrix( reflectVec, viewMatrix );', 'reflectVec = bendToRoom( transformDirectionByInverseViewMatrix( reflectVec, viewMatrix ) );');
}

/** A grid of light points that fills a room, or an empty stand-in. */
export function roomGrid(room, level, storey, high) {
  const w = (room.w - 0.4) * FT, d = (room.d - 0.4) * FT, h = high * FT;
  const many = (v, step, most) => Math.max(2, Math.min(most, Math.round(v / step)));
  const g = new LightProbeGridWebGL(w, h, d, many(w, 0.95, 7), 3, many(d, 0.95, 7));
  g.position.set((room.x + room.w / 2) * FT, (level * storey) * FT + h / 2, (room.y + room.d / 2) * FT);
  g._ensureTextures();
  g.updateBoundingBox();
  g.points = g.resolution.x * g.resolution.y * g.resolution.z;
  return g;
}

/** Where daylight enters a room: its two largest windows, in metres. */
export function windowsOf(floor, room, level, storey, isOpen) {
  const list = [];
  for (const w of floor.walls) {
    if (w.kind === 'rail' || (w.a !== room.id && w.b !== room.id)) continue;
    const other = floor.rooms.find((r) => r.id === (w.a === room.id ? w.b : w.a));
    if (!isOpen(other)) continue;
    const dir = w.b === room.id ? 1 : -1; // towards the room
    for (const o of w.openings) {
      if (o.kind === 'door' || o.kind === 'entrance') continue;
      const mid = w.from + (o.from + o.to) / 2, wide = o.to - o.from, high = o.head - o.sill, y = level * storey + (o.sill + o.head) / 2;
      list.push({
        x: (w.vertical ? w.at : mid) * FT, y: y * FT, z: (w.vertical ? mid : w.at) * FT,
        dx: w.vertical ? dir : 0, dz: w.vertical ? 0 : dir, w: wide * FT, h: high * FT, area: wide * high * FT * FT,
        shade: other ? 0.6 : 1, // a balcony or porch keeps some of the sky out
      });
    }
  }
  return list.sort((p, q) => q.area - p.area).slice(0, 2);
}

/** Averages many slightly different pictures of a still view into one. */
export class BlendPass extends Pass {
  constructor() {
    super();
    const make = () => new THREE.WebGLRenderTarget(1, 1, { type: THREE.HalfFloatType, depthBuffer: false });
    this.old = make();
    this.next = make();
    this.count = 1;
    this.mat = new THREE.ShaderMaterial({
      uniforms: { now: { value: null }, old: { value: null }, share: { value: 1 } },
      vertexShader: 'varying vec2 at; void main() { at = uv; gl_Position = vec4( position.xy, 0.0, 1.0 ); }',
      // Very bright specks are held back, or they would flicker in.
      fragmentShader: 'varying vec2 at; uniform sampler2D now, old; uniform float share; void main() { vec4 c = min( texture2D( now, at ), vec4( 12.0 ) ); gl_FragColor = share > 0.999 ? c : mix( texture2D( old, at ), c, share ); }',
      depthTest: false, depthWrite: false,
    });
    this.quad = new FullScreenQuad(this.mat);
  }

  setSize(w, h) {
    this.old.setSize(w, h);
    this.next.setSize(w, h);
  }

  render(renderer, write, read) {
    const u = this.mat.uniforms;
    u.now.value = read.texture;
    u.old.value = this.old.texture;
    u.share.value = 1 / this.count;
    renderer.setRenderTarget(this.next);
    this.quad.render(renderer);
    [this.old, this.next] = [this.next, this.old];
    u.now.value = this.old.texture;
    u.share.value = 1;
    renderer.setRenderTarget(write);
    this.quad.render(renderer);
  }
}

/** Evenly spread points in the unit square. */
export const spread = (n, k = 0) => [(0.5 + n * 0.7548776662 + k * 0.31) % 1, (0.5 + n * 0.569840291 + k * 0.67) % 1];
