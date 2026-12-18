// Tellurion · taller del relojero hecho con bloques de Minecraft de verdad: los modelos y texturas salen del jar
// del juego en ejecución (mc/bloques.js, comando mc_leer), no vienen en Treehouse. Look de shaders: luz de bloque
// y de sol horneada, rayos con polvo, bloom leve, desenfoque suave y tono cálido. Dibuja solo cuando algo cambia.
// Si no hay jar, tira error antes de tocar nada y puente.js usa el taller de respaldo (liviano.js).
import * as THREE from 'three';
import {EffectComposer} from 'three/addons/postprocessing/EffectComposer.js';
import {RenderPass} from 'three/addons/postprocessing/RenderPass.js';
import {UnrealBloomPass} from 'three/addons/postprocessing/UnrealBloomPass.js';
import {ShaderPass} from 'three/addons/postprocessing/ShaderPass.js';
import {BokehPass} from 'three/addons/postprocessing/BokehPass.js';
import {OutputPass} from 'three/addons/postprocessing/OutputPass.js';
import {Atlas, armar, item, imagen, modelo} from './mc/bloques.js';
import {crearJugador, skinDeFabrica} from './jugador.js';
import {OPCIONES, NOMBRES, TINTES, COLORES_ANILLO, diseño} from './opciones.js';
import {cartel as hacerCartel} from './render-mc.js';

const TX = 'assets/minecraft/textures/';
if (!await imagen(TX + 'block/bricks.png')) throw new Error('no hay jar de Minecraft para el taller de bloques');

const $ = s => document.querySelector(s);
const escena = $('#escena'), lienzo = $('#lienzo'), placasDiv = $('#placas'), cartel = $('#protagonist-cartel'), cargando = $('#cargando');
const movil = matchMedia('(pointer:coarse)').matches || Math.min(innerWidth, innerHeight) < 600;
const quieto = () => matchMedia('(prefers-reduced-motion: reduce)').matches;   // con animaciones de Windows apagadas: sin vaivén ni giro de planetas, pero las transiciones cortas (≤0,45 s) se animan igual
const TH = () => window.TH;
const esc = s => String(s).replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c]));
const V3 = (x, y, z) => new THREE.Vector3(x, y, z);

const renderer = new THREE.WebGLRenderer({canvas: lienzo, antialias: false, powerPreference: movil ? 'low-power' : 'default'});
renderer.debug.checkShaderErrors = false; // revisar cada shader frena el arranque (~0,15 s); los shaders son fijos
let ratio = Math.min(devicePixelRatio, 1.5); renderer.setPixelRatio(ratio);
renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.25;
const scene = new THREE.Scene(); scene.background = new THREE.Color(0x0c0a0a);
const camara = new THREE.PerspectiveCamera(54, 1, .05, 200);
scene.add(new THREE.AmbientLight(0xffd9b0, 1.3), new THREE.DirectionalLight(0xffc890, 1.3));   // solo para Vos: lo demás trae la luz horneada
const SOL = {dir: [-1, .62, -.42], color: [1.0, .72, .42], fuerza: 1.15, techo: 8};

// ---------- el cuarto: x 0..16, z 0..10, piso y=0, techo y=8; se ve desde el sur ----------
const B = [], pon = (x, y, z, m, o = {}) => B.push(typeof m === 'string' ? {x, y, z, m: 'block/' + m, ...o} : {x, y, z, m: m.n, modelo: m, ...o});
const W = 17, D = 11, H = 8, NS = {solido: false};
for (let x = -1; x <= W; x++) for (let z = -1; z <= D + 3; z++) { pon(x, 0, z, 'dark_oak_planks'); pon(x, H, z, x % 4 === 1 ? 'dark_oak_log_horizontal' : 'spruce_planks', x % 4 === 1 ? {rx: 90} : {}); }
for (let y = 1; y < H; y++) {
  for (let x = -1; x <= W; x++) { const col = x % 5 === 2 || x === -1 || x === W, ven = (x === 3 || x === 4) && y >= 3 && y <= 5; pon(x, y, -1, col ? 'dark_oak_log' : ven ? 'glass' : y === 1 ? 'stone_bricks' : 'bricks'); }
  for (let z = 0; z <= D + 3; z++) { const col = z % 5 === 2, ven = (z === 4 || z === 5 || z === 8 || z === 9) && y >= 3 && y <= 5;
    pon(-1, y, z, col ? 'dark_oak_log' : ven ? 'glass' : y === 1 ? 'stone_bricks' : 'bricks'); pon(W, y, z, col ? 'dark_oak_log' : y === 1 ? 'stone_bricks' : 'bricks'); }
}
// cofre: es una entidad del juego (textura entity/chest/normal de 64 px; en unidades de modelo, px/4)
const C = 'entity/chest/normal', f = (uv, extra = {}) => ({uv, texture: C, ...extra});
const COFRE = {n: 'cofre', ao: true, lleno: false, elems: [
  {from: [1, 0, 1], to: [15, 10, 15], faces: {up: f([3.5, 4.75, 7, 8.25]), down: f([7, 4.75, 10.5, 8.25]), south: f([3.5, 8.25, 7, 10.75], {rotation: 180}), north: f([10.5, 8.25, 14, 10.75], {rotation: 180}), west: f([0, 8.25, 3.5, 10.75], {rotation: 180}), east: f([7, 8.25, 10.5, 10.75], {rotation: 180})}},
  {from: [1, 9, 1], to: [15, 14, 15], faces: {up: f([3.5, 0, 7, 3.5]), down: f([7, 0, 10.5, 3.5]), south: f([3.5, 3.5, 7, 4.75], {rotation: 180}), north: f([10.5, 3.5, 14, 4.75], {rotation: 180}), west: f([0, 3.5, 3.5, 4.75], {rotation: 180}), east: f([7, 3.5, 10.5, 4.75], {rotation: 180})}},
  {from: [7, 7, 15], to: [9, 11, 16], faces: {south: f([.25, .25, .75, 1.25], {rotation: 180}), up: f([.25, 0, .75, .25]), down: f([.75, 0, 1.25, .25]), west: f([0, .25, .25, 1.25]), east: f([.75, .25, 1, 1.25])}}]};
// pared del fondo: reloj de pie, estantería giratoria y vitrina de mundos
pon(5, 1, 0, 'dark_oak_planks'); pon(5, 2, 0, 'dark_oak_door_bottom_left', {ry: 270, ...NS}); pon(5, 3, 0, 'dark_oak_door_top_left', {ry: 270, ...NS}); pon(5, 4, 0, 'stripped_dark_oak_log'); pon(5, 5, 0, 'dark_oak_slab');
for (let x = 7; x <= 8; x++) { pon(x, 1, 0, 'bookshelf'); pon(x, 2, 0, 'bookshelf'); pon(x, 3, 0, 'dark_oak_slab'); }
for (const x of [9, 15]) for (let y = 1; y <= 5; y++) pon(x, y, 0, 'dark_oak_log');
for (let x = 9; x <= 15; x++) pon(x, 6, 0, 'dark_oak_log_horizontal', {rx: 90, ry: 90});
pon(16, 1, 0, 'bookshelf'); pon(16, 2, 0, 'bookshelf');
// mesa del relojero (crear mundos) y mesada del rincón de herramientas (ajustes)
for (let x = 3; x <= 5; x++) pon(x, 1, 2, 'dark_oak_slab_top'); pon(3, 2, 2, 'lantern', NS);
pon(10, 1, 7, 'dark_oak_slab_top'); pon(11, 1, 7, 'dark_oak_slab_top');
pon(0, 1, 0, 'barrel'); pon(1, 1, 0, 'barrel'); pon(0, 2, 0, 'barrel'); pon(0, 1, 1, COFRE, {ry: 90, ...NS}); pon(2, 1, 0, COFRE, NS);
// mesa grande y banco de trabajo desordenado a la izquierda
for (let x = 7; x <= 10; x++) for (let z = 5; z <= 7; z++) pon(x, 1, z, 'dark_oak_slab_top');
pon(1, 1, 3, 'cartography_table'); pon(1, 1, 4, 'smithing_table'); pon(1, 1, 5, 'crafting_table'); pon(1, 1, 6, 'dark_oak_slab_top'); pon(1, 1, 7, 'dark_oak_slab_top');
pon(2, 1, 9, 'anvil', {ry: 90, ...NS}); pon(1, 1, 9, 'grindstone', NS); pon(1, 1, 10, 'loom', {ry: 90});
// derecha: cofres y barriles, pociones, campana
pon(16, 1, 2, COFRE, {ry: 270, ...NS}); pon(16, 1, 3, 'barrel'); pon(16, 1, 4, 'barrel'); pon(16, 2, 4, 'brewing_stand', NS); pon(16, 2, 3, 'barrel'); pon(16, 1, 6, 'bell_floor', NS); pon(16, 1, 9, 'potted_fern', NS); pon(15, 1, 10, 'barrel');
// velas, faroles, cadenas, alfombras y telarañas
pon(7, 2, 7, 'candle_three_candles_lit', NS); pon(1, 2, 4, 'candle_three_candles_lit', NS); pon(1, 2, 7, 'lantern', NS); pon(16, 3, 4, 'lantern', NS);
for (const [x, z] of [[4, 4], [14, 7], [8, 9]]) { pon(x, 7, z, 'chain', NS); pon(x, 6, z, 'chain', NS); pon(x, 5, z, 'lantern_hanging', NS); }
for (let x = 6; x <= 11; x++) for (let z = 8; z <= 10; z++) pon(x, 1, z, (x + z) % 2 ? 'red_carpet' : 'brown_carpet', NS);
for (let x = 3; x <= 5; x++) for (let z = 4; z <= 7; z++) pon(x, 1, z, x === 4 ? 'brown_carpet' : 'red_carpet', NS);
for (const [x, y, z] of [[0, 7, 0], [16, 7, 0], [0, 7, 10], [16, 7, 1], [1, 7, 0], [6, 7, 0], [15, 7, 0], [0, 6, 0]]) pon(x, y, z, 'cobweb', NS);
const marcos = [[6, 3, 0, 'clock'], [6, 4, 0, 'filled_map'], [7, 4, 0, 'paper'], [8, 4, 0, 'map'], [5, 4, 1, 'clock']];
for (const [x, y, z] of marcos) pon(x, y, z, 'item_frame', {ry: 180, ...NS});

// ---------- piezas de los tellurions (todo va al atlas de una vez) ----------
const BIOMA = {pasto: ['moss_block', 'oak_leaves', 'dirt', 'mossy_cobblestone'], nieve: ['snow_block', 'packed_ice', 'stone', 'powder_snow'], desierto: ['sand', 'smooth_sandstone', 'terracotta', 'red_sand'],
  nether: ['netherrack', 'magma_block', 'nether_wart_block', 'crimson_nylium'], amatista: ['amethyst_block', 'budding_amethyst', 'smooth_basalt', 'calcite'], end: ['end_stone', 'end_stone_bricks', 'obsidian', 'purpur_block'], oceano: ['prismarine', 'dark_prismarine', 'sand', 'prismarine_bricks'],
  mesa: ['red_sand', 'orange_terracotta', 'terracotta', 'yellow_terracotta'], cerezo: ['cherry_leaves', 'pink_wool', 'dirt', 'moss_block'], hongos: ['mycelium', 'red_mushroom_block', 'dirt', 'brown_mushroom_block'], sculk: ['sculk', 'sculk_catalyst', 'deepslate', 'sculk']};
const METAL = {laton: ['cut_copper', 'copper_block'], cobre: ['exposed_cut_copper', 'exposed_copper'], hierro: ['iron_block', 'smooth_stone'], oro: ['gold_block', 'raw_gold_block']};
const PEDESTAL = {madera: 'dark_oak_planks', piedra: 'stone_bricks', obsidiana: 'obsidian', cuarzo: 'quartz_bricks'};
const COLOR_METAL = {laton: 0xd9a441, cobre: 0xc8754a, hierro: 0xcfd3d6, oro: 0xf3cc4a};
const LUNA = {roca: 'cobblestone', hielo: 'packed_ice', lava: 'magma_block', oro: 'gold_block', calabaza: 'pumpkin_side', esmeralda: 'emerald_block'};
const SOLES = {prendido: 'glowstone', dormido: 'ochre_froglight', apagado: 'redstone_lamp'};
const LANAS = ['red', 'orange', 'yellow', 'lime', 'green', 'cyan', 'light_blue', 'blue', 'purple', 'magenta', 'pink'].map(c => c + '_wool');
const PIEZAS = ['lightning_rod', 'polished_andesite', 'end_rod', 'chain', 'lodestone', 'chiseled_copper', 'white_wool', 'smooth_quartz', 'lever', 'flower_pot',
  ...Object.values(BIOMA).flat(), ...Object.values(METAL).flat(), ...Object.values(PEDESTAL), ...Object.values(LUNA), ...Object.values(SOLES), ...LANAS].map(n => 'block/' + n);
const CREATE = ['cogwheel', 'cogwheel_shaftless', 'large_cogwheel', 'large_cogwheel_shaftless'].map(n => 'create:block/' + n);   // del jar del usuario; si no está, quedan vacíos
const atlas = await new Atlas().preparar([...new Set(B.filter(b => !b.modelo).map(b => b.m)), COFRE, ...PIEZAS, ...CREATE]);
const sala = await armar(B, {atlas, ambiente: .035, sol: SOL}); scene.add(sala);
const luz = sala.userData.luz, luzEn = (x, y, z) => luz.get(x + ',' + y + ',' + z) || 0, brillo = l => { const k = l / 15; return .07 + k / (4 - 3 * k); };

// ítems en los marcos y sueltos sobre las mesas; cuadros en las paredes
const nombreItem = n => n === 'clock' ? 'clock_00' : n === 'compass' ? 'compass_00' : n;
async function suelto(n, x, y, z, {rx = -Math.PI / 2, rz = 0, esc: e = .42, l} = {}) {
  const img = await imagen(TX + 'item/' + nombreItem(n) + '.png'); if (!img) return; const it = item(img); it.scale.setScalar(e); it.position.set(x, y, z); it.rotation.set(rx, 0, rz, 'YXZ');
  it.material.color.setScalar(Math.min(1.2, brillo(l ?? luzEn(Math.floor(x), Math.floor(y), Math.floor(z))) * 1.15)); scene.add(it);
}
const sueltos = [...marcos.map(([x, y, z, n]) => suelto(n, x + .5, y + .5, z + 1 / 16 + .045, {rx: 0, esc: z ? .62 : .5, l: luzEn(x, y, z + 1)})),
  ...[['map', 7.6, 5.4, .3], ['clock', 9.9, 5.5, -.6], ['compass', 10.2, 7.2, .9], ['iron_ingot', 7.4, 7.3, .2], ['gold_nugget', 7.8, 7.5, 1.4], ['shears', 10.4, 6.3, 2.1], ['paper', 9.6, 7.5, -.2],
    ['clock', 1.4, 3.6, .4], ['gold_nugget', 1.6, 4.4, 1], ['copper_ingot', 1.3, 6.5, .2], ['spyglass', 1.5, 7.3, 1.2], ['paper', 1.6, 6.9, -.4], ['iron_nugget', 1.3, 7.7, 2], ['brush', 1.6, 5.6, .7],
    ['filled_map', 3.5, 2.4, .2], ['paper', 4.1, 2.6, -.3], ['map', 4.6, 2.4, .5], ['shears', 5.4, 2.7, 1.9], ['brush', 3.3, 2.8, .9], ['clock', 4.9, 2.75, -.4]]
    .map(([n, x, z, r], i) => suelto(n, x, 2.01 + i * .0007, z, {rz: r, esc: .4})),
    ...[['glass_bottle', 7.3, 3.73, .55], ['honey_bottle', 7.75, 3.73, .5], ['potion', 16.5, 3.3, 1.5], ['glass_bottle', 16.5, 3.3, 2.2]]
    .map(([n, x, y, z]) => suelto(n, x, y, z, {rx: 0, esc: .45})),
  ...[['wanderer', 16.94, 3.5, 7.5, -Math.PI / 2], ['kebab', .06, 3.5, 2.5, Math.PI / 2], ['sunflowers', 16.94, 5, 5, -Math.PI / 2]].map(async ([n, x, y, z, ry]) => {
    const img = await imagen(TX + 'painting/' + n + '.png'); if (!img) return; const t = new THREE.Texture(img); t.needsUpdate = true; t.magFilter = t.minFilter = THREE.NearestFilter; t.generateMipmaps = false; t.colorSpace = THREE.SRGBColorSpace;
    const m = new THREE.Mesh(new THREE.PlaneGeometry(img.width / 16, img.height / 16), new THREE.MeshBasicMaterial({map: t})); m.material.color.setScalar(brillo(luzEn(Math.floor(x + (ry > 0 ? .5 : -.5)), Math.floor(y), Math.floor(z))) * 1.2);
    m.position.set(x, y, z); m.rotation.y = ry; scene.add(m); })];
await Promise.all(sueltos);

// ---------- rayos de sol por las ventanas y polvo flotando ----------
const Ds = V3(...SOL.dir).normalize().negate();
const matRayo = new THREE.ShaderMaterial({transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide, uniforms: {col: {value: new THREE.Color(1.0, .7, .38)}},
  vertexShader: 'varying vec2 vU; void main(){ vU = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.); }',
  fragmentShader: 'uniform vec3 col; varying vec2 vU; void main(){ float a = (1.-vU.y) * smoothstep(0.,.25,vU.x) * smoothstep(1.,.75,vU.x) * smoothstep(0.,.08,vU.y); gl_FragColor = vec4(col * a * .14, 1.); }'});
function rayo(x0, y0, z0, ancho, alto, eje) {
  const L = 9, g = new THREE.BufferGeometry(), p = [], u = [], ix = [];
  for (let k = 0; k < 3; k++) {
    const o = eje === 'z' ? [0, 0, k * ancho / 2] : [k * ancho / 2, 0, 0], a = [x0 + o[0], y0, z0 + o[2]], top = [a[0], a[1] + alto, a[2]];
    const b = [a[0] + Ds.x * L, a[1] + Ds.y * L, a[2] + Ds.z * L], bt = [top[0] + Ds.x * L, top[1] + Ds.y * L, top[2] + Ds.z * L], s = p.length / 3;
    p.push(...a, ...top, ...bt, ...b); u.push(0, 0, 1, 0, 1, 1, 0, 1); ix.push(s, s + 1, s + 2, s, s + 2, s + 3);
  }
  g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(u, 2)); g.setIndex(ix); scene.add(new THREE.Mesh(g, matRayo));
}
rayo(0, 3, 4, 2, 3, 'z'); rayo(0, 3, 8, 2, 3, 'z'); rayo(3, 3, 0, 2, 3, 'x');
{ const p = []; for (let k = 0; k < 420; k++) { const t = Math.random() * 7, v = k % 3, y0 = 3 + Math.random() * 3, [x0, z0] = v === 2 ? [3 + Math.random() * 2, 0] : [0, (v ? 8 : 4) + Math.random() * 2]; p.push(x0 + Ds.x * t, y0 + Ds.y * t, z0 + Ds.z * t); }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3));
  scene.add(new THREE.Points(g, new THREE.PointsMaterial({color: 0xffd9a0, size: .03, transparent: true, opacity: .8, blending: THREE.AdditiveBlending, depthWrite: false}))); }

// ---------- tellurions de bloques según el diseño del caballete ----------
const cache = new Map(), memo = (k, f) => { if (!cache.has(k)) cache.set(k, f()); return cache.get(k); };
const bloques = (L, amb) => armar(L, {atlas, ambiente: amb});
const R = 3.3, ALTO = 8.75;   // radio base del planeta (en bloques del planeta, que va a escala .5) y altura de su centro
// ---------- engranajes: tren que encastra, sin atravesarse ni flotar ----------
// paso P (largo de arco por diente) igual en todos: así cualquier par encastra. Radio primitivo r = N·P/2π.
// engranajes de Create: el chico de 8 dientes (radio primitivo ½ bloque) y el grande de 16 (1 bloque): el grande gira a la mitad
const PASO = Math.PI / 8, MOD = PASO / Math.PI, GROSOR = .19, DIENTES = {chicos: [8, 8, 8, 8, 8, 8, 8], mixtos: [16, 8, 16, 8, 16, 8, 16], grandes: [16, 16, 16, 16, 16, 16, 16]};
const rPrim = n => n * PASO / (2 * Math.PI), rTope = n => rPrim(n) + MOD * .55;
function trenEngranajes(cant, tipo) {   // posiciones en el plano (centro del eje = 0,0), sin solapes entre no vecinos
  const Ns = DIENTES[tipo] || DIENTES.mixtos, gs = [];
  if (!cant) return gs;
  gs.push({N: Ns[0], x: 0, z: 0, A: 0, B: 1});
  let rumbo = 0;
  for (let k = 1; k < cant && k < Ns.length; k++) {   // cant cuenta también el del eje central
    const p = gs[k - 1], N = Ns[k], d = rPrim(p.N) + rPrim(N);
    const vueltas = [70, -70, 110, -110, 30, -30, 150, -150, 0].map(g => g * Math.PI / 180);
    let ok = null;
    for (const v of vueltas) {
      const phi = k === 1 ? v * 0 + rumbo : rumbo + v, x = p.x + d * Math.cos(phi), z = p.z - d * Math.sin(phi);
      if (gs.every((o, j) => j === k - 1 || Math.hypot(o.x - x, o.z - z) >= rTope(o.N) + rTope(N) + .12)) { ok = {phi, x, z}; break; }
      if (k === 1) break;
    }
    if (!ok) break;   // no entra uno más: el tren queda más corto, nunca roto
    rumbo = ok.phi;
    // fase: diente contra hueco en el punto de contacto; velocidad opuesta según la razón de dientes
    const q = p.N / N;
    gs.push({N, x: ok.x, z: ok.z, B: -q * p.B, A: ok.phi + Math.PI + Math.PI / N - q * (p.A - ok.phi)});
  }
  return gs;
}
const geoEngr = n => memo('geoEngr|' + n, () => {
  const r = rPrim(n), rt = rTope(n), rr = r - MOD * .65, f = new THREE.Shape(), p = 2 * Math.PI / n;
  for (let j = 0; j < n; j++) { const a = j * p;
    for (const [ang, rad] of [[a - .3 * p, rr], [a - .14 * p, rt], [a + .14 * p, rt], [a + .3 * p, rr]]) { const x = Math.cos(ang) * rad, y = Math.sin(ang) * rad; j || ang !== a - .3 * p ? f.lineTo(x, y) : f.moveTo(x, y); } }
  f.closePath();
  const ag = (x, y, rad) => { const h = new THREE.Path(); h.absarc(x, y, rad, 0, Math.PI * 2, true); f.holes.push(h); };
  ag(0, 0, .13); if (n >= 12) for (let i = 0; i < 4; i++) ag(Math.cos(i * Math.PI / 2 + .4) * r * .55, Math.sin(i * Math.PI / 2 + .4) * r * .55, r * .17);
  const g = new THREE.ExtrudeGeometry(f, {depth: GROSOR, bevelEnabled: false, curveSegments: 6}); g.rotateX(-Math.PI / 2); return g;   // queda acostado, de y=0 a y=GROSOR
});
const matEngr = () => memo('matEngr', () => new THREE.MeshStandardMaterial({color: 0x8a6a42, roughness: .9, flatShading: true}));   // réplica en abeto si no hay jar de Create
// modelo real de Create leído del jar del usuario (cogwheel / large_cogwheel; el del eje central sin su eje propio)
const cogCreate = (N, central) => memo(['cog', N, central].join('|'), () => bloques([{x: 0, y: 0, z: 0, m: 'create:block/' + (N > 8 ? 'large_' : '') + 'cogwheel' + (central ? '_shaftless' : ''), solido: false}], .6)
  .then(m => { let n = 0; m.traverse(o => { if (o.isMesh) n += o.geometry.attributes.position?.count || 0; }); if (!n) return null; const g = new THREE.Group(); m.position.set(-.5, -.5, -.5); g.add(m); return g; }).catch(() => null));
const matEje = memo('matEje', () => new THREE.MeshStandardMaterial({color: 0x3a3a3a, metalness: .4, roughness: .6}));
// ---------- base: crece hasta cubrir el tren de engranajes (ninguno queda en el aire) ----------
function base(d, est, tren) {
  const ext = tren.reduce((e, o) => Math.max(e, Math.abs(o.x) + rTope(o.N), Math.abs(o.z) + rTope(o.N)), 0), H = Math.max(2, Math.ceil(ext + .3 - .5));
  return memo(['base', d.metal, d.pedestal, d.formaBase, est, H, tren.map(o => `${o.x.toFixed(2)},${o.z.toFixed(2)},${o.N}`).join(';')].join('|'), () => {
    const T = [], p = (x, y, z, m, o = {}) => T.push({x, y, z, m: 'block/' + m, ...o}), [m1, m2] = METAL[d.metal] || METAL.laton, ped = PEDESTAL[d.pedestal];
    const red = d.formaBase === 'redonda', en = (x, z, h) => red ? Math.hypot(x, z) <= h + .35 : true, orilla = (x, z, h) => Math.abs(x) === h || Math.abs(z) === h || (red && Math.hypot(x, z) > h - .7);
    const bajo = (x, z) => tren.some(o => { const dx = Math.max(Math.abs(o.x - x) - .5, 0), dz = Math.max(Math.abs(o.z - z) - .5, 0); return Math.hypot(dx, dz) < rTope(o.N); });
    // capas de abajo hacia arriba (todo desde y=0: nada queda metido en la mesa); la escalonada tiene escalones de verdad
    const capas = [], esc = d.formaBase === 'escalonada';
    if (esc) capas.push([H + 2, () => ped || m1], [H + 1, (x, z, h) => orilla(x, z, h) ? m1 : m2]);
    else if (ped) capas.push([H + 1, () => ped]);
    capas.push([H, (x, z, h) => orilla(x, z, h) ? m1 : m2]);
    capas.forEach(([h, mat], y) => { for (let x = -h; x <= h; x++) for (let z = -h; z <= h; z++) if (en(x, z, h)) p(x, y, z, mat(x, z, h)); });
    const yD = capas.length, c = tren.length ? 1 : 0;   // cubierta: bajo cada engranaje y en el centro
    for (let x = -H; x <= H; x++) for (let z = -H; z <= H; z++) if ((Math.abs(x) <= c && Math.abs(z) <= c) || (en(x, z, H) && bajo(x, z))) p(x, yD, z, tren.length ? 'polished_andesite' : m1);
    for (let y = 1; y <= 5; y++) p(0, yD + y, 0, est === 'apagado' ? 'chain' : 'end_rod', NS);
    p(0, yD + 6, 0, SOLES[est]);
    return bloques(T, .5).then(g => ({g, H: capas[0][0], lift: yD - 1})); });
}
// ---------- brazos: el principal lleva el planeta; los demás, mundos chicos a otra altura y velocidad ----------
function brazo(metal, L, y = 5, fin = null) {
  return memo(['brazo', metal, L, y, fin].join('|'), () => { const A = [], q = (x, yy, z, m, o = {}) => A.push({x, y: yy, z, m: 'block/' + m, ...o});
    for (let x = 1; x < L; x++) q(x, y, 0, 'lightning_rod', {rx: 90, ry: 90, solido: false});
    q(-1, y, 0, 'lightning_rod', {rx: 90, ry: 270, solido: false}); q(-2, y, 0, 'lodestone'); q(L, y, 0, (METAL[metal] || METAL.laton)[1]);
    if (fin) q(L, y - 1, 0, fin); else q(L, y + 1, 0, 'lightning_rod', NS);   // los extra cuelgan su mundito abajo
    return bloques(A, .5); });
}
function planeta(d) {
  return memo(['pl', d.sup, d.bloque, d.forma, d.tamPl, d.anillos, d.matAnillo, d.nubes].join('|'), () => { const P = [], [a0, b, c, e] = BIOMA[d.sup] || BIOMA.pasto, a = d.bloque || a0, h3 = (x, y, z) => (x * 7 + y * 13 + z * 31) & 7;
    const Rp = +d.tamPl || R, an = +d.anillos || 0, rAn = Rp + (an === 2 || an === 3 ? 3.4 : 2.3), lim = Math.ceil(rAn + 1.5);
    const dentro = (x, y, z) => d.forma === 'cubo' ? Math.max(Math.abs(x), Math.abs(y), Math.abs(z)) <= Rp * .76 : d.forma === 'facetado' ? Math.abs(x) + Math.abs(y) + Math.abs(z) <= Rp * 1.27
      : d.forma === 'achatado' ? Math.hypot(x, y * 1.6, z) <= Rp : d.forma === 'dona' ? Math.hypot(Math.hypot(x, z) - Rp * .62, y) <= Rp * .42 : Math.hypot(x, y, z) <= Rp;
    const borde = (x, y, z) => [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]].some(([i, j, k]) => !dentro(x + i, y + j, z + k));
    for (let x = -lim; x <= lim; x++) for (let y = -Math.ceil(Rp + 2); y <= Math.ceil(Rp + 2); y++) for (let z = -lim; z <= lim; z++) {
      const r = Math.hypot(x, y, z), h = h3(x, y, z);
      if (dentro(x, y, z)) { if (borde(x, y, z)) P.push({x, y, z, m: 'block/' + (d.bloque ? (h < 6 ? a : e) : h < 5 ? a : h < 7 ? b : e)}); }
      else if (d.nubes === 'si' && r > Rp + .5 && r < Rp + 1.4 && (h === 3 || h === 5) && y > -3) P.push({x, y, z, m: 'block/white_wool'});
      else if (an && y === 0 && r > Rp + 1.4 && r < rAn && !(an === 3 && r > Rp + 2.2 && r < Rp + 2.7)) P.push({x, y, z, m: 'block/' + (d.matAnillo || 'smooth_quartz')});
    }
    return bloques(P, .65).then(g => { g.position.set(-.5, -.5, -.5); return g; }); });
}
const luna = n => memo('luna|' + n, () => bloques([{x: 0, y: 0, z: 0, m: 'block/' + n}], .7).then(g => { g.position.set(-.5, -.5, -.5); const w = new THREE.Group(); w.add(g); return w; }));
const lanaDe = n => { let h = 0; for (const ch of String(n)) h = (h * 31 + ch.charCodeAt(0)) >>> 0; return LANAS[h % LANAS.length]; };
const vivos = new Set();
async function crearTellurion(m) {
  const d = diseño(m), est = m.estado === 'prendido' ? 'prendido' : m.estado === 'apagado' ? 'apagado' : 'dormido';
  const Rp = (+d.tamPl || R) * .5, an = +d.anillos || 0, rFuera = an ? (Rp * 2 + (an >= 2 ? 3.4 : 2.3)) * .5 : Rp;   // radios reales (el planeta va a escala .5)
  const L = Math.max(+d.largo || 6, Math.ceil(rFuera + 1.2)), nb = Math.min(4, Math.max(1, +d.brazos || 1)), tren = trenEngranajes(Math.min(6, +d.engr || 0), d.dientes);
  // brazos extra: todos en la fila 4 y a la misma velocidad, repartidos parejo: nunca se cruzan entre ellos ni con el principal (fila 5)
  const extras = Array.from({length: nb - 1}, (_, i) => ({L: Math.max(3, L - 1), fin: LUNA[Object.keys(LUNA)[(i + 1) % 6]]}));
  const [B0, ga, gp, ...gx] = await Promise.all([base(d, est, tren), brazo(d.metal, L), planeta(d), ...extras.map(x => brazo(d.metal, x.L, 4, x.fin))]);
  const g = new THREE.Group(), orb = new THREE.Group(), eje = new THREE.Group(), pl = new THREE.Group();
  g.add(B0.g.clone()); orb.add(ga.clone()); orb.position.y = B0.lift; g.add(orb);   // todo lo de arriba sube con las capas de la base
  pl.add(gp.clone()); pl.scale.setScalar(.5); eje.position.set(L + .5, ALTO, .5); eje.rotation.z = .41; eje.add(pl); orb.add(eje);
  if (d.tinte) pl.traverse(o => { if (o.isMesh && o.material.color) { o.material = o.material.clone(); o.material.color.set(d.tinte); o.userData.propio = true; } });
  if (d.atm) { const at = new THREE.Mesh(new THREE.IcosahedronGeometry(rFuera + .45, 2), new THREE.MeshBasicMaterial({color: d.atm, transparent: true, opacity: .16, blending: THREE.AdditiveBlending, depthWrite: false})); eje.add(at); }
  const lunas = [], nombres = [...Array(Math.min(5, +d.lunas || 0)).fill(null), ...(m.amigos || [])];
  for (const [i, n] of nombres.entries()) { const l = (await luna(n == null ? LUNA[d.tipoLuna] || LUNA.roca : lanaDe(n))).clone(); l.scale.setScalar(n == null ? .5 : .4);
    l.userData = {a: i * 2.4, v: .5 + (i % 3) * .15, r: rFuera + .7 + (i % 4) * .42}; eje.add(l); lunas.push(l); }
  // brazos extra: cada uno en su propio eje, arrancando repartidos y a otra velocidad
  const orbs = extras.map((x, i) => { const o = new THREE.Group(); o.add(gx[i].clone()); o.position.y = B0.lift; o.rotation.y = (i + 1) * 2 * Math.PI / nb; g.add(o); return {o, k: 1.6, abanico: nb > 2 ? -.5 + i / (nb - 2) : .25}; });
  // engranajes: el primero rodea el eje central y gira con el brazo; cada vecino al revés y según sus dientes
  const yG = 2 + B0.lift, engr = [];
  for (const [k, t] of tren.entries()) {
    const c = await cogCreate(t.N, !k); let o;
    if (c) { o = c.clone(); if (t.N > 8) o.scale.set(1.13, 1, 1.13); o.position.set(t.x + .5, yG + .5, t.z + .5); }   // el eje del modelo apoya en la base
    else { o = new THREE.Mesh(geoEngr(t.N), matEngr()); o.position.set(t.x + .5, yG + .4, t.z + .5);
      const pin = new THREE.Mesh(memo('geoPin', () => new THREE.CylinderGeometry(.12, .12, .5, 6)), matEje); pin.position.set(t.x + .5, yG + .25, t.z + .5); if (k) g.add(pin); }
    g.add(o); engr.push({o, A: t.A, B: t.B});
  }
  g.userData = {orb, pl, lunas, orbs, engr, extras: [], vel: est === 'prendido' ? .4 : est === 'apagado' ? 0 : .12, ajuste: Math.min(1.1, 8.6 / Math.max(L + .5 + rFuera + (nombres.length ? 1.6 : 0), (B0.H + .5) * 1.7)), diseño: d, tren};
  // en la estantería: la base entra en su lugar y el brazo (que ahí se mece hacia la sala) no invade a los vecinos
  const u = g.userData, alcance = L + .5 + rFuera + (nombres.length ? 1.6 : 0);
  u.ajusteV = Math.min(u.ajuste, 1.08 / (ESC_VIT * (2 * B0.H + 1)), .6 / (ESC_VIT * alcance * Math.sin(.45)), 2.2 / (ESC_VIT * (ALTO + rFuera + B0.lift + 1)));
  for (const e of engr) e.o.rotation.y = e.A + e.B * orb.rotation.y;
  vivos.add(g); return g;
}
function soltar(g) { if (!g) return; vivos.delete(g); g.parent?.remove(g); g.traverse(o => { if (o.isMesh && o.geometry.type === 'IcosahedronGeometry') { o.geometry.dispose(); o.material.dispose(); } if (o.userData.propio) o.material.dispose(); }); }

// ---------- Vos ----------
const jugador = crearJugador(); scene.add(jugador);
jugador.updateMatrixWorld(true); { const cj = new THREE.Box3().setFromObject(jugador); jugador.scale.multiplyScalar(1.8 / (cj.max.y - cj.min.y)); }
jugador.traverse(o => { if (o.isMesh && o.material) (Array.isArray(o.material) ? o.material : [o.material]).forEach(m => m.color && m.color.setScalar(Math.min(1, brillo(luzEn(12, 2, 6)) * 1.3))); });
const nombreJug = document.createElement('button'); nombreJug.type = 'button'; nombreJug.className = 'etiqueta-mc jugador'; escena.append(nombreJug);
nombreJug.onclick = () => TH().abrirAjuste('cuenta');
function ponerSkin(src) {
  if (src == null || typeof src === 'number') { skinDeFabrica(src || 0).then(c => { if (c) { jugador.userData.ponerSkin(c); pedir(); } }); return; }
  const img = new Image(); img.onload = () => { jugador.userData.ponerSkin(img); pedir(); }; img.src = src;
}
const invisible = geo => new THREE.Mesh(geo, invisible.mat ??= new THREE.MeshBasicMaterial({visible: false}));
const hitRelojero = invisible(new THREE.BoxGeometry(1, 1, 1)); scene.add(hitRelojero); hitRelojero.userData = {accion: () => TH().abrirAjuste('cuenta'), clave: 'jugador'};
// al costado de la mesa, de perfil y mirando el tellurion; su nombre no tapa las placas de la vitrina
const LUGAR_JUGADOR = {h: [12.9, 7.5], v: [12.6, 6.4]};
function ubicarJugador(modo) {
  const [x, z] = LUGAR_JUGADOR[modo]; jugador.position.set(x, 1.06, z); jugador.rotation.y = Math.atan2(8.5 - x, 6.2 - z);
  jugador.updateMatrixWorld(true); const cj = new THREE.Box3().setFromObject(jugador, true), t = cj.getSize(V3()); hitRelojero.scale.set(t.x + .2, t.y + .1, t.z + .2); cj.getCenter(hitRelojero.position);
}

// ---------- mesa (el mundo elegido) y estantería giratoria de mundos (de a 8; gira dentro de la pared con las palancas) ----------
const MESA = V3(8.5, 2, 6.2), ESC_MESA = .3, ESC_VIT = .17, POR = 8;
const mesa = new THREE.Group(); mesa.position.copy(MESA); scene.add(mesa);
const hitMesa = invisible(new THREE.BoxGeometry(2, 3.4, 2)); hitMesa.position.set(0, 1.6, 0); mesa.add(hitMesa);
const giro = new THREE.Group(); giro.position.set(12.5, 0, .5); scene.add(giro);
{ const L = []; for (let x = 0; x <= 4; x++) L.push({x, y: 1, z: 0, m: 'block/dark_oak_slab'}, {x, y: 3, z: 0, m: 'block/dark_oak_slab_top'});
  bloques(L, 1).then(m => { m.position.set(-2.5, 0, -.5); giro.add(m); pedir(); }); }
const slots = Array.from({length: POR}, (_, i) => {
  const pos = V3(-1.875 + (i % 4) * 1.25, i < 4 ? 1.5 : 4, .05), hit = invisible(new THREE.BoxGeometry(1.15, 2.4, .9)); hit.position.copy(pos).add(V3(0, .8, 0)); giro.add(hit);
  const ancla = new THREE.Object3D(); ancla.position.copy(pos).add(V3(0, -.25, .45)); giro.add(ancla);
  const letrero = hacerCartel(THREE, {ancho: 1.12, alto: .34}); letrero.position.copy(ancla.position).add(V3(0, 0, .03)); letrero.visible = false; giro.add(letrero);   // cartel de madera en el 3D
  return {i, pos, hit, ancla, letrero, fila: i < 4 ? 0 : 1, mundo: null, nuevo: false, tel: null, clave: ''};
});
const vitrina = {userData: {slots, palancas: []}};
// palancas de Minecraft de tamaño normal, en los troncos del marco: la izquierda gira hacia atrás y la derecha hacia adelante.
// Base y palo se arman por separado (del modelo block/lever del jar) para poder bajar el palo con animación.
const palancas = [];
for (const [x, dir] of [[9.5, -1], [15.5, 1]]) {
  const g = new THREE.Group(); g.position.set(x, 3.5, 1); scene.add(g);
  const pared = new THREE.Group(); pared.rotation.x = Math.PI / 2; g.add(pared);   // de pared: el palo sale hacia la sala
  const eje = new THREE.Group(); eje.position.set(0, 1 / 16, 0); pared.add(eje);
  const hit = invisible(new THREE.BoxGeometry(.55, .75, .5)); hit.position.z = .2; g.add(hit);
  const quieta = Math.PI / 4 * (dir < 0 ? 1 : -1);   // cada una apunta hacia su lado
  modelo('block/lever').then(async M => {
    const [baseE, paloE] = M.elems, sinGiro = {...paloE, rotation: undefined};
    const [mb, mp] = await Promise.all([bloques([{x: 0, y: 0, z: 0, modelo: {...M, elems: [baseE]}, solido: false}], 1), bloques([{x: 0, y: 0, z: 0, modelo: {...M, elems: [sinGiro]}, solido: false}], 1)]);
    mb.position.set(-.5, 0, -.5); pared.add(mb); mp.position.set(-.5, -1 / 16, -.5); eje.add(mp); eje.rotation.x = quieta; pedir();
  });
  let tirando = false;
  hit.userData = {clave: 'palanca', txt: dir < 0 ? '◀ Girar la estantería' : 'Girar la estantería ▶', accion: () => {
    girar(dir); if (tirando) return; tirando = true;
    tween(160, k => eje.rotation.x = quieta * (1 - 2 * suave(k))).then(() => tween(260, k => eje.rotation.x = -quieta + 2 * quieta * suave(k))).then(() => { tirando = false; });
  }};
  g.userData = {hit}; palancas.push(g);
}
vitrina.userData.palancas = palancas;
// engranajes de cobre sobre la mesa del relojero (giran despacio cuando la escena está viva)
const engranajes = [];
for (const [x, z, e, N] of [[3.9, 2.2, .3, 16], [4.45, 2.1, .3, 8], [3.65, 2.7, .28, 8]]) cogCreate(N, true).then(async c => {   // de Create si está el jar; si no, cobre
  const g = new THREE.Group(); g.position.set(x, 2, z);
  if (c) { const m = c.clone(); m.scale.setScalar(e); m.position.y = .14 * e; g.add(m); }
  else { const m = await bloques([{x: 0, y: 0, z: 0, m: 'block/chiseled_copper'}], 1); m.scale.set(e * .7, e * .25, e * .7); m.position.set(-e * .35, 0, -e * .35); g.add(m); }
  scene.add(g); engranajes.push(g); pedir(); });
let grupos = 1, girando = false, pendiente = false, prot = null, protClave = '', idPintar = 0;
const clave = m => m ? [m.id, m.estado, m.amigos.length, m.amigos.join(','), m.planeta, JSON.stringify(m.diseño || {})].join('|') : '';
const otros = () => { const p = TH().protagonista(); return TH().mundosVisibles().filter(m => m !== p); };
async function ponerProtagonista(m) {
  const k = clave(m); hitMesa.userData.accion = m ? () => TH().elegir(m) : null;
  if (k === protClave) return; protClave = k; const id = ++idPintar;
  const g = m ? await crearTellurion(m) : null; if (id !== idPintar) { soltar(g); return; }
  soltar(prot); prot = g; if (g) { g.scale.setScalar(ESC_MESA * (g.userData.ajuste || 1)); mesa.add(g); }
}
function enVitrina(g) {   // pose de estantería: brazo hacia la sala (-.6 compensa el giro del grupo), escala que entra en el lugar
  const u = g.userData; u.vitrina = -.6; u.fase = 0; u.orb.rotation.y = u.vitrina; for (const x of u.orbs) x.o.rotation.y = u.vitrina + x.abanico;
  for (const e of u.engr) e.o.rotation.y = e.A + e.B * u.orb.rotation.y; g.scale.setScalar(ESC_VIT * u.ajusteV);
}
async function llenar(pagina) {
  const lista = otros(), desde = pagina * POR;
  await Promise.all(slots.map(async (s, i) => {
    const m = lista[desde + i] || null, nuevo = !m && desde + i === lista.length, k = clave(m);
    s.mundo = m; s.nuevo = nuevo; s.hit.userData.accion = m ? () => aMesa(s) : nuevo ? () => TH().panelPlanos('nuevo') : null;
    s.letrero.visible = !!(m || nuevo); if (m) s.letrero.userData.poner(m.nombre, null, {prendido: '#5fd35f', dormido: '#f0c040'}[TH().txtEstado(m)[0]] || '#9a9a9a'); else if (nuevo) s.letrero.userData.poner('+ Nuevo mundo');
    if (k === s.clave) return; s.clave = k; soltar(s.tel); s.tel = null;
    if (m) { const g = await crearTellurion(m); if (s.clave !== k) { soltar(g); return; } s.tel = g; enVitrina(g); g.position.copy(s.pos); g.rotation.y = -Math.PI / 2 + .6; giro.add(g); }
  }));
}
const tweens = new Set();
function tween(ms, f) { return new Promise(ok => { if (!ms) { f(1); ok(); return; } tweens.add({t0: performance.now(), ms, f, ok}); pedir(); }); }
const suave = k => k < .5 ? 4 * k ** 3 : 1 - (-2 * k + 2) ** 3 / 2;
function saltar() { for (const tw of tweens) { tw.f(1); tw.ok(); } tweens.clear(); pedir(); }   // Esc o clic: termina ya cualquier animación
async function girar(dir) {
  if (girando || grupos < 2) return; girando = true; placasDiv.classList.add('girando'); TH().sonidoEngranajes();
  await tween(190, k => { giro.rotation.y = dir * Math.PI / 2 * k * k; });
  TH().pagina = (TH().pagina + dir + grupos) % grupos; await llenar(TH().pagina);
  await tween(230, k => { giro.rotation.y = -dir * Math.PI / 2 * (1 - k) ** 2; });
  giro.rotation.y = 0; girando = false; placasDiv.classList.remove('girando'); pintarPlacas();
  if (pendiente) { pendiente = false; pintar(); }
}
$('#girar-atras').onclick = () => girar(-1); $('#girar-adelante').onclick = () => girar(1);
addEventListener('keydown', e => {
  if (e.key === 'Escape') { if (tweens.size) { saltar(); e.stopPropagation(); return; } if (!TH().panelAbierto && foco) { enfocar(null); return; } }
  if (TH().panelAbierto ||/INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName)) return; if (e.key === 'ArrowLeft') girar(-1); if (e.key === 'ArrowRight') girar(1); });
async function aMesa(s) {
  if (girando || !s.tel) return; girando = true; const m = s.mundo, a = s.tel, b = prot;
  scene.attach(a); const pa = a.position.clone(), pb = MESA.clone(), pc = giro.localToWorld(s.pos.clone()); if (b) scene.attach(b);
  await tween(450, k => {
    const e = suave(k); a.position.lerpVectors(pa, pb, e).y += Math.sin(Math.PI * k) * 1.2; a.scale.setScalar(ESC_VIT * a.userData.ajusteV * (1 - e) + ESC_MESA * a.userData.ajuste * e);
    if (b) { b.position.lerpVectors(pb, pc, e).y += Math.sin(Math.PI * k) * .8; b.scale.setScalar(ESC_MESA * b.userData.ajuste * (1 - e) + ESC_VIT * b.userData.ajusteV * e); }
  });
  soltar(a); soltar(b); prot = null; protClave = ''; s.tel = null; s.clave = '';
  girando = false; TH().cambiarProtagonista(m);
}

// ---------- placas de latón (HTML encima del 3D) y cartel del protagonista ----------
let placas = [], modoCam = 'h', medido = false;
function pintarPlacas() {
  placas = slots.filter(s => s.mundo || s.nuevo).map(s => {
    const b = document.createElement('button'); b.type = 'button'; b.className = 'placa' + (modoCam === 'v' ? ' chica' : '');
    if (s.mundo) { const [cl] = TH().txtEstado(s.mundo); b.title = s.mundo.nombre; b.innerHTML = `<span class="est ${cl} estado"></span>${esc(s.mundo.nombre)}<span class="amigos">${s.mundo.amigos.length ? ' · ' + s.mundo.amigos.length : ''}</span>`; b.setAttribute('aria-label', `${s.mundo.nombre}: ${s.mundo.estado}`); }
    else b.textContent = '+ Nuevo mundo';
    b.onclick = () => s.hit.userData.accion && s.hit.userData.accion();
    return {b, s};
  });
  placasDiv.replaceChildren(...placas.map(p => p.b));
}
const tmp = V3();
function aPantalla(o, y) { o.getWorldPosition(tmp); if (y != null) tmp.y = y; tmp.project(camara); return [(tmp.x + 1) / 2 * escena.clientWidth, (1 - tmp.y) / 2 * escena.clientHeight, tmp.z < 1]; }
function moverPlacas() {
  const ps = placas.map(p => { const [x, y, ok] = aPantalla(p.s.ancla); return {...p, x, y, ok}; });
  const cols = slots.slice(0, 4).map(s => aPantalla(s.ancla)[0]), paso = Math.min(...cols.slice(1).map((x, i) => Math.abs(x - cols[i])));
  for (const p of ps) { const ancho = modoCam === 'v' ? Math.max(36, Math.min(120, paso - 2)) : Math.max(48, Math.min(200, paso - 6)); p.b.style.maxWidth = ancho + 'px'; const m = Math.min(ancho, p.b.offsetWidth || ancho) / 2 + 4;
    p.b.style.transform = `translate(${THREE.MathUtils.clamp(p.x, m, escena.clientWidth - m)}px,${p.y}px) translate(-50%,-50%)`; }
  for (const p of ps) p.b.hidden = !p.ok;
  if (!placasDiv.contains(document.activeElement)) return;
  tmp.set(MESA.x, MESA.y - .02, MESA.z + 1.8).project(camara);   // el cartel va en el filo de la mesa que da a la cámara
  const mc = cartel.offsetWidth / 2 + 8; cartel.style.left = THREE.MathUtils.clamp((tmp.x + 1) / 2 * escena.clientWidth, mc, escena.clientWidth - mc) + 'px'; cartel.style.top = (1 - tmp.y) / 2 * escena.clientHeight + 'px';
}
placasDiv.style.cssText += ';position:absolute'; { const st = document.createElement('style');
  st.textContent = '#placas button.placa{position:absolute;left:0;top:0;white-space:normal;overflow-wrap:anywhere;display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:3;overflow:hidden;text-align:center;font-size:10px;padding:1px 5px;line-height:1.2}#placas button.placa.chica{font-size:8.5px;-webkit-line-clamp:2;padding:1px 2px;line-height:1.15}#placas button.placa:hover,#placas button.placa:focus-visible{-webkit-line-clamp:unset;max-width:220px!important;z-index:3}'; document.head.append(st); }

// ---------- pintar (lo llama la app cada vez que cambia algo) ----------
async function pintar() {
  if (girando) { pendiente = true; return; }
  const p = TH().protagonista(), lista = otros(); grupos = Math.max(1, Math.ceil((lista.length + 1) / POR));
  TH().pagina = Math.min(Math.max(0, TH().pagina), grupos - 1);
  if (p) { const [cl, tt] = TH().txtEstado(p); cartel.innerHTML = `<b><span class="est ${cl}"></span>${esc(p.nombre)}</b><small>${esc(tt)}</small>`; cartel.hidden = false; cartel.onclick = () => TH().elegir(p); }
  else cartel.hidden = true;
  await Promise.all([ponerProtagonista(p), llenar(TH().pagina)]);
  pintarPlacas(); pedir();
}

// ---------- cámara: cerca de lo importante, con un poco de paralaje ----------
const CAM = {h: {pos: V3(10.1, 4.0, 11.7), mira: V3(10.8, 2.45, 3.4), fov: 57, amp: .45, giro: 2.6}, v: {pos: V3(9.0, 4.6, 13.2), mira: V3(11.0, 3.3, 3.0), fov: 80, amp: .35, giro: 1.55}};
function medir() {
  const w = escena.clientWidth, h = escena.clientHeight; if (!w || !h) return; renderer.setSize(w, h, false); composer.setSize(w, h);
  const antes = medido ? modoCam : ''; medido = true; modoCam = w / h < .8 ? 'v' : 'h'; const c = CAM[modoCam];
  camara.aspect = w / h; camara.fov = modoCam === 'h' ? 2 * Math.atan(Math.tan(c.fov * Math.PI / 360) * Math.max(1, 1.78 / camara.aspect)) * 180 / Math.PI : c.fov; camara.updateProjectionMatrix();
  mesa.rotation.y = c.giro; bokeh.uniforms.aspect.value = w / h;
  if (antes !== modoCam) { ubicarJugador(modoCam); pintarPlacas(); }
  pedir();
}

// ---------- objetos del taller que se tocan ----------
// el rincón de herramientas: todos los ajustes juntos sobre la mesada, al lado del tellurion; crear mundos va en la mesa del relojero
const HERR = (x, z) => [[x - .27, 2, z - .22], [x + .27, 2.55, z + .22], [0, 1]];
const OBJETOS = {
  reloj_pie: ['Reloj', 'Rendimiento', 'rendimiento', ...HERR(10.3, 7.3)],
  armario: ['Cofre', 'Java y memoria', 'java', ...HERR(10.85, 7.3)],
  catalejo: ['Catalejo', 'Shaders y Distant Horizons', 'graficos', ...HERR(11.4, 7.3)],
  cajonera: ['Barril', 'Espacio y limpieza', 'espacio', ...HERR(11.95, 7.3)],
  tablon: ['Libro de novedades', 'Actualizaciones', 'novedades', ...HERR(10.55, 7.75)],
  caballete: ['Yunque', 'Apariencia del planeta', 'apariencia', ...HERR(11.15, 7.75)],
  banco_lupa: ['Mesa de trabajo', 'Revisar la compu y los mundos', 'revisar', ...HERR(11.75, 7.75)],
  banco_planos: ['Mesa del relojero', 'Crear un mundo nuevo', 'planos', [3, 1, 2], [6, 2.9, 3], [0, 1]],
};
for (const [n, x, z] of [['clock', 10.3, 7.3], ['spyglass', 11.4, 7.3], ['writable_book', 10.55, 7.75]]) suelto(n, x, 2.22, z, {rx: 0, esc: .42, l: luzEn(10, 2, 7)});
for (const [n, x, z] of [[COFRE, 10.85, 7.3], ['barrel', 11.95, 7.3], ['anvil', 11.15, 7.75], ['crafting_table', 11.75, 7.75]])
  bloques([typeof n === 'string' ? {x: 0, y: 0, z: 0, m: 'block/' + n} : {x: 0, y: 0, z: 0, m: n.n, modelo: n}], 1).then(m => { m.scale.setScalar(.34); m.position.set(x - .17, 2, z - .17); scene.add(m); pedir(); });
const objetos = Object.entries(OBJETOS).map(([k, [nombre, que, panel, a, b, fr]]) => {
  const caja = new THREE.Box3(V3(...a), V3(...b)), hit = invisible(new THREE.BoxGeometry(1, 1, 1)); caja.getSize(hit.scale); caja.getCenter(hit.position); scene.add(hit);
  hit.userData = {clave: k, accion: () => TH().abrirAjuste(panel)};
  const et = document.createElement('button'); et.type = 'button'; et.className = 'etiqueta-mc'; et.innerHTML = `<b>${nombre}</b><small>${que}</small>`; et.onclick = hit.userData.accion; et.hidden = true; escena.append(et);
  return {k, nombre, que, panel, hit, caja, et, frente: new THREE.Vector2(...fr).normalize(), centro: caja.getCenter(V3())};
});
const porClave = Object.fromEntries(objetos.map(o => [o.k, o]));
const contorno = new THREE.LineSegments(new THREE.EdgesGeometry(new THREE.BoxGeometry(1, 1, 1)), new THREE.LineBasicMaterial({color: 0xffd27a}));
contorno.visible = false; scene.add(contorno);
let apuntado = null, verEtiquetas = false;
const etSlot = document.createElement('div'); etSlot.className = 'etiqueta-mc'; etSlot.hidden = true; etSlot.style.pointerEvents = 'none'; escena.append(etSlot); let slotAp = null;
function marcar(hit) {
  const sl = hit && (slots.find(s => s.hit === hit && (s.mundo || s.nuevo)) || (hit.userData.clave === 'palanca' && grupos > 1 ? {hit, txt: hit.userData.txt} : null)) || null;   // mundo de la estantería: contorno y cartelito con el nombre entero
  if (sl !== slotAp) { slotAp = sl; if (sl) etSlot.innerHTML = sl.txt ? `<b>${sl.txt}</b>` : sl.mundo ? `<b>${TH().iconoMundo?.(sl.mundo.id) ? `<img class="ico-mundo" src="${TH().iconoMundo(sl.mundo.id)}" alt="">` : ''}${esc(sl.mundo.nombre)}</b><small>${esc(TH().txtEstado(sl.mundo)[1])}</small>` : '<b>+ Nuevo mundo</b>'; }
  contorno.visible = !!hit && hit !== hitMesa && (!slots.some(s => s.hit === hit) || !!sl) && (hit.userData.clave !== 'palanca' || !!sl);
  if (contorno.visible) { const c = new THREE.Box3().setFromObject(hit); c.getCenter(contorno.position); c.getSize(contorno.scale).multiplyScalar(1.04); }
  const antes = apuntado; apuntado = contorno.visible ? hit.userData.clave : null; if (apuntado === 'reloj_pie' && antes !== apuntado) TH().tic?.();   // tic-tac al apuntar el reloj
}

// ---------- enfocar un objeto (el panel se abre al costado en compu y abajo en celu) ----------
const ARRIBA = V3(0, 1, 0);
function poseDe(k) {
  if (k === 'banco_planos' && armado) return modoCam === 'h' ? {pos: PUESTO.clone().add(V3(1.2, 1.7, 4.1)), mira: PUESTO.clone().add(V3(1.35, 1.1, 0)), amp: .15} : {pos: PUESTO.clone().add(V3(.4, 2.2, 5.2)), mira: PUESTO.clone().add(V3(0, .4, 0)), amp: .1};
  const o = k === 'jugador' ? {centro: hitRelojero.position.clone(), caja: new THREE.Box3().setFromObject(hitRelojero), frente: new THREE.Vector2(-.3, 1).normalize()} : porClave[k];
  if (!o) return null;
  const t = o.caja.getSize(V3()), tm = Math.max(t.x, t.y, t.z), h = modoCam === 'h', d = h ? tm * 1.1 + 2.2 : tm * 1.5 + 3, c = o.centro.clone();
  const pos = c.clone().add(V3(o.frente.x * d, tm * .35 + (h ? .7 : 1.3), o.frente.y * d));
  pos.x = THREE.MathUtils.clamp(pos.x, .3, 16.2); pos.z = THREE.MathUtils.clamp(pos.z, .6, 13); pos.y = Math.min(pos.y, 7.2);
  const dir = c.clone().sub(pos).normalize(), der = V3().crossVectors(dir, ARRIBA).normalize(), mira = c.clone();
  if (h) mira.addScaledVector(der, pos.distanceTo(c) * .3); else mira.y -= pos.distanceTo(c) * .42;
  return {pos, mira, amp: .15};
}
const pose = {pos: V3(), mira: V3(), amp: .4};
let foco = null, desde = null, kPose = 1, idPose = 0;
function enfocar(k) {
  if (k === foco) return; foco = k; desde = {pos: pose.pos.clone(), mira: pose.mira.clone(), amp: pose.amp}; kPose = 0; const id = ++idPose;
  placasDiv.hidden = !!k; cartel.style.visibility = k ? 'hidden' : '';
  tween(450, x => { if (id === idPose) kPose = suave(x); });
}
// mesa de planos: vista previa en vivo del planeta nuevo, sobre el atril
const PUESTO = V3(4.4, 2.02, 2.5);
let armado = null, armadoClave = '', idArmado = 0;
let previa = null;   // la vista previa por defecto se arma de antemano (y se compila) para que "nuevo mundo" no tironee
async function precrear() {
  if (previa || armado) return; const d = diseño({}), g = await crearTellurion({estado: 'dormido', amigos: [], planeta: d.sup, diseño: d});
  if (previa || armado) { soltar(g); return; } g.position.copy(PUESTO); g.scale.setScalar(1e-4); scene.add(g); renderer.compile(scene, camara); scene.remove(g); previa = {k: JSON.stringify(d), g};
}
async function banco(on, dis) {
  const k = on && dis ? JSON.stringify(dis) : '';
  if (on && dis && k !== armadoClave) {
    armadoClave = k; const id = ++idArmado; let g;
    if (previa && previa.k === k) { g = previa.g; previa = null; } else g = await crearTellurion({estado: 'dormido', amigos: [], planeta: dis.sup, diseño: dis});
    if (id !== idArmado) { soltar(g); return; } soltar(armado); armado = g; g.scale.setScalar(.2 * (g.userData.ajuste || 1)); g.position.copy(PUESTO); g.rotation.y = .4; scene.add(g);
  }
  if (!on && armado) { const g = armado; armado = null; armadoClave = ''; idArmado++; tween(250, x => g.scale.setScalar(.2 * (g.userData.ajuste || 1) * (1 - x))).then(() => { soltar(g); setTimeout(precrear, 800); }); }
  if (on) enfocar('banco_planos'); else if (foco === 'banco_planos') enfocar(null);
  pedir();
}
const puntero = new THREE.Vector2(), mirada = new THREE.Vector2(), tmpA = V3(), foc = V3();
let camLibre = null;
function moverCamara(dt, t) {
  mirada.lerp(puntero, 1 - Math.exp(-dt * 3));
  const meta = (foco && poseDe(foco)) || CAM[modoCam];
  if (desde && kPose < 1) { pose.pos.lerpVectors(desde.pos, meta.pos, kPose); pose.mira.lerpVectors(desde.mira, meta.mira, kPose); pose.amp = desde.amp + (meta.amp - desde.amp) * kPose; }
  else { pose.pos.copy(meta.pos); pose.mira.copy(meta.mira); pose.amp = meta.amp; }
  const dir = tmpA.copy(pose.mira).sub(pose.pos).normalize(), der = V3().crossVectors(dir, ARRIBA).normalize(), arr = V3().crossVectors(der, dir);
  const vaiven = quieto() ? 0 : Math.sin(t * .23) * .05;
  camara.position.copy(pose.pos).addScaledVector(der, mirada.x * pose.amp + vaiven).addScaledVector(arr, mirada.y * pose.amp * .45); camara.lookAt(pose.mira);
  if (camLibre) { camara.position.copy(camLibre[0]); camara.lookAt(camLibre[1]); }
  // el desenfoque sigue a lo que se mira: el tellurion de la mesa o el objeto enfocado
  foc.copy(foco ? (foco === 'banco_planos' ? PUESTO : foco === 'jugador' ? hitRelojero.position : porClave[foco]?.centro || MESA) : MESA); if (!foco) foc.y += .9;
  bokeh.uniforms.focus.value = camara.position.distanceTo(foc);
}
function moverEtiquetas() {
  etSlot.hidden = !slotAp || !!foco || girando;
  if (!etSlot.hidden) { const [x, y] = aPantalla(slotAp.hit, slotAp.hit.getWorldPosition(tmp).y + (slotAp.txt ? .5 : 1.3)), m = etSlot.offsetWidth / 2 + 4; etSlot.style.transform = `translate(${THREE.MathUtils.clamp(x, m, escena.clientWidth - m)}px,${y}px) translate(-50%,-100%)`; }
  for (const o of objetos) {
    const [x, y, ok] = aPantalla(o.hit, o.caja.max.y + .15), ver = ok && !foco && (verEtiquetas || apuntado === o.k);
    o.et.hidden = !ver; if (ver) { const m = o.et.offsetWidth / 2 + 4, xx = THREE.MathUtils.clamp(x, m, escena.clientWidth - m); o.et.style.transform = `translate(${xx}px,${Math.max(o.et.offsetHeight + 4, y)}px) translate(-50%,-100%)`; }
  }
  const [x, y, ok] = aPantalla(hitRelojero, hitRelojero.position.y + hitRelojero.scale.y / 2 + .12);
  nombreJug.textContent = TH().nick ? TH().nick() : 'Vos'; nombreJug.hidden = !ok || (foco && foco !== 'jugador');
  nombreJug.style.transform = `translate(${x}px,${y}px) translate(-50%,-100%)`;
}

// ---------- pasadas de shader: bloom leve, desenfoque suave, color cálido con viñeta ----------
const composer = new EffectComposer(renderer);
composer.addPass(new RenderPass(scene, camara));
const bloom = new UnrealBloomPass(new THREE.Vector2(256, 256), .42, .55, .92); composer.addPass(bloom);
{ const t = bloom.setSize.bind(bloom); bloom.setSize = (w, h) => t(w / 2, h / 2); }   // bloom a media resolución: solo faroles y antorchas pasan el umbral
let bokehSi = true;   // desenfoque leve solo con la cámara quieta
const bokeh = new BokehPass(scene, camara, {focus: 6, aperture: .0005, maxblur: .0022}); composer.addPass(bokeh);
composer.addPass(new ShaderPass({uniforms: {tDiffuse: {value: null}}, vertexShader: 'varying vec2 vU; void main(){ vU = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.); }',
  fragmentShader: `uniform sampler2D tDiffuse; varying vec2 vU; void main(){ vec4 c = texture2D(tDiffuse, vU); vec3 x = c.rgb;
    float l = dot(x, vec3(.299,.587,.114)); x = mix(vec3(l), x, 1.12); x *= vec3(1.06, 1.0, .9); x += vec3(.012,.006,0.) * (1. - l);
    float v = smoothstep(.95, .35, length(vU - .5)); x *= mix(.55, 1., v); gl_FragColor = vec4(x, c.a); }`}));
composer.addPass(new OutputPass());
new ResizeObserver(medir).observe(escena);

// ---------- puntero: paralaje, toques y deslizar sobre la vitrina ----------
const ray = new THREE.Raycaster(), ndc = new THREE.Vector2();
function tocar(e) {
  const r = lienzo.getBoundingClientRect(); ndc.set((e.clientX - r.left) / r.width * 2 - 1, -(e.clientY - r.top) / r.height * 2 + 1); ray.setFromCamera(ndc, camara);
  const capas = [[...slots.map(s => s.hit), ...palancas.map(g => g.userData.hit)], [hitRelojero, ...objetos.map(o => o.hit)], [hitMesa]];
  if (foco) capas[0] = [];
  for (const c of capas) { const h = ray.intersectObjects(c, false).find(h => h.object.userData.accion); if (h) return h; }
  return null;
}
let abajo = null;
lienzo.addEventListener('pointerdown', e => { pedir(); if (tweens.size && (desde && kPose < 1 || girando)) { saltar(); abajo = null; return; } abajo = {x: e.clientX, y: e.clientY, h: tocar(e)}; });
let rueda = 0;   // la rueda gira la estantería (un paso por cada "muesca" acumulada)
lienzo.addEventListener('wheel', e => { if (foco || TH().panelAbierto) return; e.preventDefault(); e.stopPropagation(); rueda += Math.abs(e.deltaY) > Math.abs(e.deltaX) ? e.deltaY : e.deltaX;
  if (Math.abs(rueda) >= 60) { if (!girando) girar(Math.sign(rueda)); rueda = 0; } }, {passive: false});
lienzo.addEventListener('pointermove', e => {
  pedir(); const r = lienzo.getBoundingClientRect();
  if (e.pointerType === 'mouse') { puntero.set((e.clientX - r.left) / r.width * 2 - 1, -((e.clientY - r.top) / r.height * 2 - 1)); const h = tocar(e); escena.classList.toggle('apuntando', !!h); marcar(h && h.object); }
  else if (abajo) puntero.set(THREE.MathUtils.clamp((e.clientX - abajo.x) / r.width * 3, -1, 1), THREE.MathUtils.clamp(-(e.clientY - abajo.y) / r.height * 3, -1, 1));
});
addEventListener('pointerup', e => {
  if (!abajo) return; const dx = e.clientX - abajo.x, dy = e.clientY - abajo.y, h = abajo.h; abajo = null;
  if (e.pointerType !== 'mouse') puntero.set(0, 0);
  if (Math.hypot(dx, dy) < 10) { const h2 = tocar(e); if (h2) h2.object.userData.accion(); return; }
  if (h && slots.some(s => s.hit === h.object) && Math.abs(dx) > 50 && Math.abs(dx) > Math.abs(dy)) girar(dx < 0 ? 1 : -1);
});
lienzo.addEventListener('pointerleave', () => { puntero.set(0, 0); marcar(null); escena.classList.remove('apuntando'); pedir(); });

// ---------- bucle bajo demanda: solo dibuja cuando algo cambia; en reposo, 0 cuadros ----------
// vivo mientras hay animación o hubo un toque hace poco; después los planetas giran a pocos cuadros un rato y se duerme.
// Oculta, minimizada o con TH_DORMIR (jugando) no dibuja nada.
const VIVO_MS = 2500, AMBIENTE_MS = 15000, FPS_AMBIENTE = 10;
const reloj = new THREE.Clock(); let tAnim = 0, ultimo = performance.now(), idR = 0, idT = 0, cuandoT = 0, idDormir = 0, libre = false, libreAntes = false;
let cuadros = 0, tFps = 0, fpsBajo = 0; window.__fps = 0; window.__cuadros = 0;
const ocupado = () => tweens.size > 0 || mirada.distanceToSquared(puntero) > 1e-5;
function pedir() { ultimo = performance.now(); programar(); }
function programar() {
  if (idR || document.hidden) return;
  if (window.TH_DORMIR && window.TH_DORMIR()) { if (!idDormir) idDormir = setTimeout(() => { idDormir = 0; programar(); }, 2000); return; }
  const q = performance.now() - ultimo, tope = (window.TH_FPS && window.TH_FPS()) || 0;
  let fps;
  if (ocupado() || q < VIVO_MS) fps = tope;
  else if (!quieto() && planetasGiran && q < AMBIENTE_MS) fps = tope ? Math.min(tope, FPS_AMBIENTE) : FPS_AMBIENTE;
  else { libre = false; return; }
  const espera = fps ? 1000 / fps : 0, cuando = performance.now() + espera;
  if (idT) { if (cuando >= cuandoT - 1) return; clearTimeout(idT); idT = 0; }
  libre = !espera;
  if (libre) { idR = requestAnimationFrame(cuadro); return; }
  cuandoT = cuando; idT = setTimeout(() => { idT = 0; idR = requestAnimationFrame(cuadro); }, espera);
}
document.addEventListener('visibilitychange', () => { if (!document.hidden) { reloj.getDelta(); pedir(); } });
addEventListener('focus', pedir);
let planetasGiran = (() => { try { return localStorage.getItem('oc-gira') !== '0' && localStorage.getItem('oc-gira') !== 'no'; } catch (e) { return true; } })();
function cuadro() {
  idR = 0; if (document.hidden) return;
  const dt = Math.min(reloj.getDelta(), .2), ahora = performance.now(); tAnim += dt;
  for (const tw of tweens) { const k = Math.min(1, (ahora - tw.t0) / tw.ms); tw.f(k); if (k >= 1) { tweens.delete(tw); tw.ok(); } }
  const lento = quieto() || !planetasGiran ? 0 : 1;
  for (const g of vivos) {
    const u = g.userData; u.pl.rotation.y += (u.vel ? .9 : 0) * dt * lento;
    if (u.vitrina != null) {   // en la estantería se mece hacia la sala: nunca cruza a los vecinos
      u.fase = (u.fase || 0) + u.vel * 3 * dt * lento; u.orb.rotation.y = u.vitrina + .45 * Math.sin(u.fase);
      for (const x of u.orbs) x.o.rotation.y = u.vitrina + x.abanico + .2 * Math.sin(u.fase * 1.3 + 1);
    } else { u.orb.rotation.y += u.vel * dt * lento; for (const x of u.orbs) x.o.rotation.y += u.vel * x.k * dt * lento; }
    for (const e of u.engr) e.o.rotation.y = e.A + e.B * u.orb.rotation.y;   // engranajes atados al brazo: siempre coherentes
    for (const l of u.lunas) { const d = l.userData; d.a += d.v * dt * lento * (u.vel ? 1 : 0); l.position.set(Math.cos(d.a) * d.r, Math.sin(d.a * 2) * .2, Math.sin(d.a) * d.r); }
  }
  for (const g of engranajes) g.rotation.y += (g === engranajes[1] ? -.8 : .6) * dt * lento;
  jugador.userData.animar(tAnim, quieto()); moverCamara(dt, tAnim); bokeh.enabled = bokehSi && !ocupado(); composer.render(); if (placasDiv.contains(document.activeElement)) moverPlacas(); moverEtiquetas();
  window.__cuadros++;
  if (libre && libreAntes) {   // calidad: solo se mide en ráfagas a FPS libre
    cuadros++; tFps += dt;
    if (cuadros >= 45) {
      window.__fps = Math.round(cuadros / tFps); cuadros = 0; tFps = 0;
      if (window.__fps < 40) { if (++fpsBajo === 2) { if (bokehSi) bokehSi = false; else if (bloom.enabled && ratio <= 1) bloom.enabled = false; ratio = Math.max(1, ratio - .5); renderer.setPixelRatio(ratio); medir(); fpsBajo = 0; } } else fpsBajo = 0;
    }
  } else { cuadros = 0; tFps = 0; }
  libreAntes = libre;
  programar();
}
function cabeza(src) {   // cara de la skin (con la capa de arriba) en un canvas de 8x8
  const c = document.createElement('canvas'); c.width = c.height = 8; const x = c.getContext('2d');
  const dib = i => { x.drawImage(i, 8, 8, 8, 8, 0, 0, 8, 8); x.drawImage(i, 40, 8, 8, 8, 0, 0, 8, 8); };
  if (typeof src === 'string') { const i = new Image(); i.onload = () => dib(i); i.src = src; } else skinDeFabrica(src || 0).then(c => c && dib(c));
  return c;
}
async function foto(w, h, modo) {   // captura quieta (para pruebas): sin cambiar el estado de la app
  const c = CAM[modo || modoCam]; renderer.setPixelRatio(1); renderer.setSize(w, h, false); composer.setSize(w, h);
  camara.aspect = w / h; camara.fov = c.fov; camara.updateProjectionMatrix(); camara.position.copy(c.pos); camara.lookAt(c.mira); composer.render();
  const blob = await new Promise(r => lienzo.toBlob(r, 'image/png')); renderer.setPixelRatio(ratio); medir(); return {blob};
}
const P_ = f => (...a) => { const r = f(...a); pedir(); return r; };
window.escena3d = {pintar: P_(pintar), girar: P_(girar), banco: P_(banco), enfocar: P_(enfocar), ponerSkin: P_(ponerSkin), cabeza, pedir, bloques: true,
  planetasGiran(v) { planetasGiran = v !== false; pedir(); }, opciones: OPCIONES, nombres: NOMBRES, tintes: TINTES, coloresAnillo: COLORES_ANILLO, diseño,
  get objetos() { return objetos.map(o => ({k: o.k, nombre: o.nombre, que: o.que, panel: o.panel})); }, etiquetas(v) { verEtiquetas = v; pedir(); },
  hora(v) { renderer.toneMappingExposure = {0: 1.4, 1: 1.25, 2: .95}[v] ?? 1.25; pedir(); }, get cuadros() { return window.__cuadros; }, get fps() { return window.__fps; },
  debug: {camara, palancas, caras: [vitrina], aPantalla, tweens, hitRelojero, hitMesa, objetos, jugador, renderer, composer, bloom, bokeh, foto, scene, mesa, CAM, slots, engranajes, faltan: () => [...atlas.imgs].filter(([n, i]) => !i && !n.startsWith("create:")).map(([n]) => n), get prot() { return prot; }, get foco() { return foco; },
    tocarEn(x, y) { const h = tocar({clientX: x, clientY: y}); return h ? (h.object === hitMesa ? 'mesa' : slots.findIndex(s => s.hit === h.object) > -1 ? 'slot' + slots.findIndex(s => s.hit === h.object) : h.object.userData.clave) : null; },
    mirar(p, m) { camLibre = p ? [V3(...p), V3(...m)] : null; pedir(); }}};
ponerSkin(TH().skin ? TH().skin() : 0); medir(); await pintar();
renderer.compile(scene, camara); composer.render();   // todos los shaders compilados antes de mostrar: nada se recompila al interactuar
cargando.hidden = true; pedir(); setTimeout(precrear, 1200);
