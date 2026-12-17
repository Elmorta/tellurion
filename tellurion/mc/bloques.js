// Bloques de Minecraft en three.js a partir de los modelos y texturas del juego (assets del jar).
// Una estructura entera = una malla (atlas de 16 px, filtro nearest, luz horneada en el color de vértice):
//  - sombreado por cara como el juego: arriba 1.0, norte/sur 0.8, este/oeste 0.6, abajo 0.5
//  - luz de bloque (linternas, velas, varas del End) por inundación de 15 a 0, curva del juego, tono cálido
//  - oclusión ambiental suave por vértice en las caras de bloques enteros
import * as THREE from 'three';

// En Treehouse los archivos salen del jar del juego (comando mc_leer, de a tandas); fuera de Treehouse, de una carpeta assets/ al lado.
const ruta = (n, tipo) => { const [ns, p] = n.includes(':') ? n.split(':') : ['minecraft', n]; return 'assets/' + ns + '/' + tipo + '/' + p + (tipo === 'textures' ? '.png' : '.json'); };   // también 'create:...' (del jar de Create del usuario)
const RAIZ = new URL('./', import.meta.url).href, inv = window.__TAURI__?.core?.invoke;
let tanda = null;
function delJar(r) {   // junta los pedidos de un mismo momento en una sola llamada
  if (!tanda) { tanda = new Map(); setTimeout(async () => { const t = tanda; tanda = null; const ks = [...t.keys()];
    let v = []; try { v = await inv('mc_leer', {rutas: ks}); } catch (e) { console.warn('mc_leer', e); }
    ks.forEach((k, i) => t.get(k).forEach(ok => ok(v[i] ?? null))); }, 8); }
  return new Promise(ok => { const l = tanda.get(r) || []; l.push(ok); tanda.set(r, l); });
}
export async function leer(r) {   // texto (.json) o URL de imagen (.png); null si no está
  if (inv) return delJar(r);
  if (r.endsWith('.png')) return RAIZ + r;
  try { const x = await fetch(RAIZ + r); return x.ok ? x.text() : null; } catch (e) { return null; }
}
export const imagen = r => leer(r).then(u => u && new Promise(ok => { const i = new Image(); i.onload = () => ok(i); i.onerror = () => ok(null); i.src = u; }));
const DIRS = {down: [0, -1, 0], up: [0, 1, 0], north: [0, 0, -1], south: [0, 0, 1], west: [-1, 0, 0], east: [1, 0, 0]};
export const LUZ = {'block/lantern': 15, 'block/lantern_hanging': 15, 'block/soul_lantern': 10, 'block/end_rod': 14, 'block/glowstone': 15, 'block/sea_lantern': 15, 'block/shroomlight': 15,
  'block/candle_one_candle_lit': 3, 'block/candle_two_candles_lit': 6, 'block/candle_three_candles_lit': 9, 'block/candle_four_candles_lit': 12, 'block/torch': 14, 'block/wall_torch': 14, 'block/redstone_lamp_on': 15, 'block/campfire': 15};
const TINTE = {grass: 0x79c05a, foliage: 0x59ae30};
const TINTADOS = {'block/grass_block': 'grass', 'block/short_grass': 'grass', 'block/oak_leaves': 'foliage', 'block/spruce_leaves': 0x619961, 'block/birch_leaves': 0x80a755, 'block/vine': 'foliage', 'block/fern': 'grass', 'block/potted_fern': 'grass'};

// ---------- modelos ----------
const crudos = new Map();
async function json(n) { if (!crudos.has(n)) crudos.set(n, leer(ruta(n, 'models')).then(t => t ? JSON.parse(t) : null)); return crudos.get(n); }
const modelos = new Map();
export async function modelo(n) {
  n = n.replace(/^minecraft:/, ''); if (modelos.has(n)) return modelos.get(n);
  const p = (async () => {
    let tex = {}, el = null, ao = true, cadena = [], m = await json(n);
    while (m) { cadena.push(m); m = m.parent && !m.parent.startsWith('builtin/') ? await json(m.parent.replace(/^minecraft:/, '')) : null; }
    for (const c of cadena.reverse()) { Object.assign(tex, c.textures || {}); if (c.elements) el = c.elements; if (c.ambientocclusion === false) ao = false; }
    const res = t => { let k = 0; while (t && t.startsWith('#') && k++ < 10) t = tex[t.slice(1)]; return t ? t.replace(/^minecraft:/, '') : null; };
    const elems = (el || []).map(e => ({...e, faces: Object.fromEntries(Object.entries(e.faces || {}).map(([d, f]) => [d, {...f, texture: res(f.texture)}]).filter(([, f]) => f.texture))}));
    const lleno = elems.length === 1 && elems[0].from.every(v => v === 0) && elems[0].to.every(v => v === 16) && !elems[0].rotation && Object.keys(elems[0].faces).length === 6;
    return {n, elems, ao, lleno};
  })();
  modelos.set(n, p); return p;
}

// ---------- atlas ----------
export class Atlas {
  constructor() { this.celdas = new Map(); this.imgs = new Map(); }
  async cargar(nombres) {
    const nuevos = [...new Set(nombres)].filter(n => !this.imgs.has(n));
    const ims = await Promise.all(nuevos.map(n => imagen(ruta(n, 'textures'))));
    nuevos.forEach((n, i) => { if (!ims[i]) console.warn('sin textura', n); this.imgs.set(n, ims[i]); });
  }
  async preparar(nombresModelo) {   // carga de una vez las texturas de todos los modelos que se van a usar (el atlas se arma una sola vez)
    const ms = await Promise.all([...new Set(nombresModelo)].map(n => typeof n === 'string' ? modelo(n) : n));
    await this.cargar(ms.flatMap(m => m.elems.flatMap(e => Object.values(e.faces).map(f => f.texture)))); return this.armar();
  }
  armar() {
    const ns = [...this.imgs.keys()].filter(n => this.imgs.get(n)).sort((a, b) => this.imgs.get(b).width - this.imgs.get(a).width);
    const area = ns.reduce((a, n) => a + this.imgs.get(n).width ** 2, 0), px = 1 << Math.ceil(Math.log2(Math.sqrt(area * 1.3)));
    const cv = document.createElement('canvas'); cv.width = cv.height = px; const g = cv.getContext('2d'); g.imageSmoothingEnabled = false;
    this.px = px; this.translucidas = new Set(); let x = 0, y = 0, fila = 0;
    for (const n of ns) {   // estantes: de la más grande a la más chica
      const i = this.imgs.get(n), w = i.width; if (x + w > px) { x = 0; y += fila; fila = 0; }
      g.drawImage(i, 0, 0, w, Math.min(w, i.height), x, y, w, w);   // animadas: el primer cuadro
      const d = g.getImageData(x, y, w, w).data; for (let a = 3; a < d.length; a += 4) if (d[a] > 0 && d[a] < 250) { this.translucidas.add(n); break; }
      this.celdas.set(n, [x, y, w]); x += w; fila = Math.max(fila, w);
    }
    this.tex = new THREE.CanvasTexture(cv); this.tex.magFilter = this.tex.minFilter = THREE.NearestFilter; this.tex.generateMipmaps = false; this.tex.colorSpace = THREE.SRGBColorSpace;
    return this;
  }
  uv(n, u, v) { const c = this.celdas.get(n) || [0, 0, 16]; return [(c[0] + u * c[2] / 16) / this.px, 1 - (c[1] + v * c[2] / 16) / this.px]; }
}

// ---------- estructura ----------
// b: lista de {x,y,z, m:'block/...', rx, ry, luz?, solido?}; devuelve una malla con la luz horneada
const clave = (x, y, z) => x + ',' + y + ',' + z;
export async function armar(bloques, {atlas, ambiente = 0.16, calido = [1.0, 0.82, 0.58], cielo = null, aoFuerza = 1, sol = null, brilloFuente = 1.9} = {}) {
  const ms = await Promise.all(bloques.map(b => b.modelo || modelo(b.m)));
  bloques.forEach((b, i) => b.mod = ms[i]);
  if (!atlas.px) { await atlas.cargar(ms.flatMap(m => m.elems.flatMap(e => Object.values(e.faces).map(f => f.texture)))); atlas.armar(); }
  const celda = new Map(); for (const b of bloques) celda.set(clave(b.x, b.y, b.z), b);
  const solido = (x, y, z) => { const b = celda.get(clave(x, y, z)); return !!b && (b.solido ?? (b.mod.lleno && !b.mod.elems.some(e => Object.values(e.faces).some(f => atlas.translucidas.has(f.texture) || /glass|leaves/.test(f.texture))))); };
  // luz de bloque: inundación desde cada fuente
  const luz = new Map(), cola = [];
  for (const b of bloques) { const l = b.luz ?? LUZ[b.m]; if (l) { luz.set(clave(b.x, b.y, b.z), l); cola.push([b.x, b.y, b.z, l]); } }
  while (cola.length) { const [x, y, z, l] = cola.shift(); if (l <= 1) continue;
    for (const d of Object.values(DIRS)) { const X = x + d[0], Y = y + d[1], Z = z + d[2], k = clave(X, Y, Z); if (solido(X, Y, Z) || (luz.get(k) || 0) >= l - 1) continue; luz.set(k, l - 1); cola.push([X, Y, Z, l - 1]); } }
  const brillo = l => { const f = l / 15; return f / (4 - 3 * f); };   // curva del juego
  const colorLuz = (l, cielo1) => { const b = brillo(l); const c = [ambiente + b * calido[0], ambiente * 1.02 + b * calido[1], ambiente * 1.15 + b * calido[2]];
    if (cielo1) for (let i = 0; i < 3; i++) c[i] += cielo1 * cielo[i]; return c; };
  const luzEn = (x, y, z) => solido(x, y, z) ? null : (luz.get(clave(x, y, z)) || 0);
  // sol: desde cada celda se camina hacia el sol; da luz si sale por un vidrio (ventana) o al cielo abierto sin chocar
  const solV = new Map(), D = sol ? new THREE.Vector3(...sol.dir).normalize() : null;
  const alSol = (x, y, z) => { if (!sol) return 0; const k = clave(x, y, z); if (solV.has(k)) return solV.get(k);
    let r = 0, px = x + .5, py = y + .5, pz = z + .5, vidrio = false;
    for (let i = 0; i < 60; i++) { px += D.x * .5; py += D.y * .5; pz += D.z * .5; const b = celda.get(clave(Math.floor(px), Math.floor(py), Math.floor(pz)));
      if (b) { if (/glass/.test(b.m)) { vidrio = true; continue; } if (b.solido === false || !solido(Math.floor(px), Math.floor(py), Math.floor(pz))) continue; r = 0; break; }
      if (py > (sol.techo ?? 99)) { r = 1; break; } r = vidrio ? 1 : r; if (i > 40) { r = 1; break; } }
    solV.set(k, r); return r; };
  const pos = [], uvs = [], col = [], idx = [], posT = [], uvT = [], colT = [], idxT = [];
  const v = new THREE.Vector3(), M = new THREE.Matrix4(), R = new THREE.Matrix4(), C = new THREE.Vector3(8, 8, 8);
  for (const b of bloques) {
    const rot = new THREE.Matrix4().makeTranslation(8, 8, 8).multiply(new THREE.Matrix4().makeRotationY(-(b.ry || 0) * Math.PI / 180)).multiply(new THREE.Matrix4().makeRotationX(-(b.rx || 0) * Math.PI / 180)).multiply(new THREE.Matrix4().makeTranslation(-8, -8, -8));
    const tinte = TINTADOS[b.m] ? new THREE.Color(typeof TINTADOS[b.m] === 'string' ? TINTE[TINTADOS[b.m]] : TINTADOS[b.m]).convertSRGBToLinear() : null;
    for (const e of b.mod.elems) {
      const [x0, y0, z0] = e.from, [x1, y1, z1] = e.to;
      R.identity();
      if (e.rotation) { const o = e.rotation.origin, a = e.rotation.angle * Math.PI / 180, ax = e.rotation.axis;
        R.makeTranslation(o[0], o[1], o[2]).multiply(ax === 'x' ? new THREE.Matrix4().makeRotationX(a) : ax === 'y' ? new THREE.Matrix4().makeRotationY(a) : new THREE.Matrix4().makeRotationZ(a));
        if (e.rotation.rescale) { const s = 1 / Math.cos(Math.abs(a)); R.multiply(new THREE.Matrix4().makeScale(ax === 'x' ? 1 : s, ax === 'y' ? 1 : s, ax === 'z' ? 1 : s)); }
        R.multiply(new THREE.Matrix4().makeTranslation(-o[0], -o[1], -o[2])); }
      M.copy(rot).multiply(R);
      for (const [d, f] of Object.entries(e.faces)) {
        const P = {north: [[x1, y1, z0], [x0, y1, z0], [x0, y0, z0], [x1, y0, z0]], south: [[x0, y1, z1], [x1, y1, z1], [x1, y0, z1], [x0, y0, z1]],
          west: [[x0, y1, z0], [x0, y1, z1], [x0, y0, z1], [x0, y0, z0]], east: [[x1, y1, z1], [x1, y1, z0], [x1, y0, z0], [x1, y0, z1]],
          up: [[x0, y1, z0], [x1, y1, z0], [x1, y1, z1], [x0, y1, z1]], down: [[x0, y0, z1], [x1, y0, z1], [x1, y0, z0], [x0, y0, z0]]}[d];
        const U = f.uv || {north: [16 - x1, 16 - y1, 16 - x0, 16 - y0], south: [x0, 16 - y1, x1, 16 - y0], west: [z0, 16 - y1, z1, 16 - y0], east: [16 - z1, 16 - y1, 16 - z0, 16 - y0], up: [x0, z0, x1, z1], down: [x0, 16 - z1, x1, 16 - z0]}[d];
        let q = [[U[0], U[1]], [U[2], U[1]], [U[2], U[3]], [U[0], U[3]]]; const k = ((f.rotation || 0) / 90) % 4; if (k) q = q.map((_, i) => q[(i + 4 - k) % 4]);
        // dirección final (la del bloque rotado) para cullface, sombra por cara y luz
        const n = new THREE.Vector3(...DIRS[d]).transformDirection(rot), nd = [Math.round(n.x), Math.round(n.y), Math.round(n.z)];
        if (f.cullface) { const cn = new THREE.Vector3(...DIRS[f.cullface]).transformDirection(rot); if (solido(b.x + Math.round(cn.x), b.y + Math.round(cn.y), b.z + Math.round(cn.z))) continue; }
        const nr = new THREE.Vector3(...DIRS[d]).transformDirection(M);
        const sombra = e.shade === false ? 1 : Math.abs(nr.y) > .7 ? (nr.y > 0 ? 1 : .5) : Math.abs(nr.z) >= Math.abs(nr.x) ? .8 : .6;
        const borde = (d === 'up' && y1 === 16) || (d === 'down' && y0 === 0) || (d === 'north' && z0 === 0) || (d === 'south' && z1 === 16) || (d === 'west' && x0 === 0) || (d === 'east' && x1 === 16);
        const tr = atlas.translucidas.has(f.texture) && /glass|water|ice|slime|honey/.test(f.texture), [P_, UV_, C_, I_] = tr ? [posT, uvT, colT, idxT] : [pos, uvs, col, idx];
        const base = P_.length / 3, fuera = borde ? [b.x + nd[0], b.y + nd[1], b.z + nd[2]] : [b.x, b.y, b.z];
        for (let i = 0; i < 4; i++) {
          v.set(...P[i]).applyMatrix4(M); const wx = b.x + v.x / 16, wy = b.y + v.y / 16, wz = b.z + v.z / 16; P_.push(wx, wy, wz);
          UV_.push(...atlas.uv(f.texture, q[i][0], q[i][1]));
          // luz suave y oclusión: las 4 celdas que tocan este vértice del lado de afuera
          let L = 0, nL = 0, ao = 1, S = 0;
          if (borde && b.mod.ao && aoFuerza) {
            const ejes = [0, 1, 2].filter(a => !nd[a]), s = ejes.map(a => (v.getComponent(a) / 16 > .5 ? 1 : -1));
            const p = fuera, c1 = [...p], c2 = [...p], c3 = [...p]; c1[ejes[0]] += s[0]; c2[ejes[1]] += s[1]; c3[ejes[0]] += s[0]; c3[ejes[1]] += s[1];
            const o1 = solido(...c1), o2 = solido(...c2), o3 = solido(...c3);
            for (const c of [p, c1, c2, c3]) { const l = luzEn(...c); if (l != null) { L += l; nL++; S += alSol(...c); } }
            ao = (o1 && o2) ? .5 : 1 - ((o1 ? 1 : 0) + (o2 ? 1 : 0) + (o3 ? 1 : 0)) * .17 * aoFuerza;
          } else { const l = luzEn(...fuera); L = l == null ? (luz.get(clave(b.x, b.y, b.z)) || 0) : l; nL = 1; S = alSol(...(l == null ? [b.x, b.y, b.z] : fuera)); }
          const lv = nL ? L / nL : 0, fuente = b.luz ?? LUZ[b.m] ?? 0, cl = colorLuz(Math.max(lv, fuente), cielo ? b.cielo || 0 : 0);
          if (sol && nL) { const lam = Math.max(0, nr.dot(D)) * .8 + .2, k = S / nL * sol.fuerza * lam; for (let j = 0; j < 3; j++) cl[j] += k * sol.color[j]; }
          if (fuente >= 10) for (let j = 0; j < 3; j++) cl[j] *= brilloFuente;   // las fuentes pasan de 1: el bloom las agarra
          const tn = tinte && f.tintindex != null ? tinte : null;
          C_.push(...cl.map((c, j) => c * sombra * ao * (tn ? [tn.r, tn.g, tn.b][j] : 1)));
        }
        I_.push(base, base + 3, base + 1, base + 1, base + 3, base + 2);
      }
    }
  }
  const malla = (p, u, c, ix, mat) => { const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(u, 2)); g.setAttribute('color', new THREE.Float32BufferAttribute(c, 3)); g.setIndex(ix); return new THREE.Mesh(g, mat); };
  const grupo = new THREE.Group();
  grupo.add(malla(pos, uvs, col, idx, new THREE.MeshBasicMaterial({map: atlas.tex, vertexColors: true, alphaTest: .5, side: THREE.DoubleSide})));
  if (idxT.length) { const t = malla(posT, uvT, colT, idxT, new THREE.MeshBasicMaterial({map: atlas.tex, vertexColors: true, transparent: true, depthWrite: false, side: THREE.DoubleSide})); t.renderOrder = 1; grupo.add(t); }
  grupo.userData.luz = luz; return grupo;
}

// ítem plano con relieve, como los del juego en la mano o en un marco (reloj, catalejo, brújula...)
export function item(img, frame = 0) {
  const w = img.width, cv = document.createElement('canvas'); cv.width = cv.height = w; const g = cv.getContext('2d'); g.drawImage(img, 0, frame * w, w, w, 0, 0, w, w);
  const d = g.getImageData(0, 0, w, w).data, op = (x, y) => x >= 0 && y >= 0 && x < w && y < w && d[(y * w + x) * 4 + 3] > 127;
  const tex = new THREE.CanvasTexture(cv); tex.magFilter = tex.minFilter = THREE.NearestFilter; tex.generateMipmaps = false; tex.colorSpace = THREE.SRGBColorSpace;
  const p = [], u = [], c = [], ix = [], e = 1 / 32;
  const quad = (a, b2, cc, dd, uv, s) => { const k = p.length / 3; p.push(...a, ...b2, ...cc, ...dd); u.push(...uv); c.push(s, s, s, s, s, s, s, s, s, s, s, s); ix.push(k, k + 1, k + 2, k, k + 2, k + 3); };
  quad([-.5, -.5, e], [.5, -.5, e], [.5, .5, e], [-.5, .5, e], [0, 0, 1, 0, 1, 1, 0, 1], 1);
  quad([.5, -.5, -e], [-.5, -.5, -e], [-.5, .5, -e], [.5, .5, -e], [1, 0, 0, 0, 0, 1, 1, 1], .8);
  for (let y = 0; y < w; y++) for (let x = 0; x < w; x++) { if (!op(x, y)) continue; const X = x / w - .5, Y = .5 - y / w, s = 1 / w, uu = (x + .5) / w, vv = 1 - (y + .5) / w, UV = [uu, vv, uu, vv, uu, vv, uu, vv];
    if (!op(x, y - 1)) quad([X, Y, e], [X + s, Y, e], [X + s, Y, -e], [X, Y, -e], UV, 1); if (!op(x, y + 1)) quad([X, Y - s, -e], [X + s, Y - s, -e], [X + s, Y - s, e], [X, Y - s, e], UV, .5);
    if (!op(x - 1, y)) quad([X, Y - s, -e], [X, Y - s, e], [X, Y, e], [X, Y, -e], UV, .6); if (!op(x + 1, y)) quad([X + s, Y - s, e], [X + s, Y - s, -e], [X + s, Y, -e], [X + s, Y, e], UV, .6); }
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); geo.setAttribute('uv', new THREE.Float32BufferAttribute(u, 2)); geo.setAttribute('color', new THREE.Float32BufferAttribute(c, 3)); geo.setIndex(ix);
  return new THREE.Mesh(geo, new THREE.MeshBasicMaterial({map: tex, vertexColors: true, alphaTest: .5, side: THREE.DoubleSide}));
}
