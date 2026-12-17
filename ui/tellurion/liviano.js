// Taller de respaldo: un taller neutro dibujado acá con canvas 2D (sin fotos, sin texturas de nadie) y zonas para tocar.
// Va cuando no hay WebGL o cuando todavía no está el jar de Minecraft para armar el taller de bloques. En reposo no gasta nada.
// Mismo contrato que escena-mc.js (window.escena3d), así el resto de la app no se entera de cuál está andando.
import {OPCIONES, TINTES, COLORES_ANILLO, diseño} from './opciones.js';
import {pintarSkin, figura} from './skin.js';

const $ = s => document.querySelector(s), TH = () => window.TH;
const esc = s => String(s).replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c]));
const escena = $('#escena'), placasDiv = $('#placas'), cartel = $('#protagonist-cartel'), cargando = $('#cargando');
$('#lienzo').hidden = true; escena.classList.add('liviano');
cargando.textContent = 'Armando el taller…';

const estilo = document.createElement('style');
estilo.textContent = `
#escena.liviano{background:#1c120a}
#escena.liviano .foto-taller{position:absolute;left:0;top:0;image-rendering:pixelated}
#escena.liviano .zonas{position:absolute;inset:0;pointer-events:none}
.zonas .zona{position:absolute;pointer-events:auto;background:transparent;border:0;padding:0;cursor:pointer}
.zonas .zona.obj{background:#3a2716;border:2px solid #7a5524;box-shadow:inset 0 1px 0 rgba(167,121,47,.35);color:#e6d9bd;text-align:left;padding:0 10px;font:inherit;display:flex;flex-direction:column;justify-content:center;overflow:hidden}
.zonas .zona.obj b{font-size:13px;line-height:1.2;white-space:nowrap}.zonas .zona.obj small{font-size:11px;opacity:.8;white-space:nowrap}
.zonas .zona.obj:hover{background:#4a321b}
.zonas .zona:hover,.zonas .zona:focus-visible{outline:2px solid #000;box-shadow:inset 0 0 0 2px rgba(255,255,255,.28)}
.zonas .zona .etiqueta-mc{left:50%;top:auto;bottom:100%;transform:translate(-50%,-4px);display:none;pointer-events:none}
.zonas .zona:hover .etiqueta-mc,.zonas .zona:focus-visible .etiqueta-mc,#escena.con-etiquetas .zonas .zona .etiqueta-mc{display:block}
.zonas .zona.jug .etiqueta-mc{display:block}
.zonas .figura{width:100%;height:100%;image-rendering:pixelated;display:block;object-fit:contain;object-position:50% 100%}
.zonas .pal{position:absolute;pointer-events:auto;transform:translate(-50%,-50%);min-width:40px}
.zonas .planeta-2d{position:absolute;image-rendering:pixelated;transform:translate(-50%,-100%);pointer-events:none;filter:drop-shadow(0 0 10px rgba(255,200,120,.45))}
#placas .placa{position:absolute;left:0;top:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-size:10px;padding:1px 5px;line-height:1.25}
.placa .mini{width:12px;height:12px;image-rendering:pixelated;vertical-align:-2px;margin-right:5px}`;
document.head.append(estilo);

// ---------- el taller, en un cuadro de 1600x900 que se escala entero (contain) ----------
const OBJ = [['reloj_pie', 'Reloj de pie', 'Rendimiento', 'rendimiento'], ['armario', 'Armario de herramientas', 'Java y memoria', 'java'],
  ['catalejo', 'Catalejo', 'Shaders y Distant Horizons', 'graficos'], ['espejo', 'Espejo y perchero', 'Cuenta y skin', 'cuenta'],
  ['cajonera', 'Cajonera', 'Espacio y limpieza', 'espacio'], ['tablon', 'Tablón de novedades', 'Actualizaciones', 'novedades'],
  ['caballete', 'Caballete', 'Apariencia', 'apariencia'], ['banco_lupa', 'Banco con lupa', 'Revisar la compu y los mundos', 'revisar'],
  ['banco_planos', 'Mesa de planos', 'Crear un mundo', 'planos']];
const Z = {w: 1600, h: 900, objetos: OBJ.map(([k, nombre, que, panel], i) => ({k, nombre, que, panel, r: [40, 70 + i * 78, 360, 132 + i * 78]})),
  jugador: [410, 360, 540, 700], mesa: [770, 560], palancas: [[985, 455], [1495, 455]],
  slots: [[1065, 322], [1170, 322], [1275, 322], [1380, 322], [1065, 512], [1170, 512], [1275, 512], [1380, 512]]};
const foto = document.createElement('canvas'); foto.className = 'foto-taller'; foto.width = Z.w / 4; foto.height = Z.h / 4; escena.prepend(foto);
// pared de tablas, piso, estante y mesa: pixeles de 4x4 en colores de madera (hecho acá, sin texturas de afuera)
{ const g = foto.getContext('2d'), W = foto.width, H = foto.height, azar = (i, j) => ((i * 73856093) ^ (j * 19349663)) >>> 0;
  const madera = (x0, y0, w, h, tabla, horiz, cs) => { for (let i = 0; i < w; i++) for (let j = 0; j < h; j++) {
    const t = Math.floor((horiz ? j : i) / tabla), r = azar(i + x0, j + y0) % 100, borde = (horiz ? j : i) % tabla === 0;
    g.fillStyle = borde ? cs[3] : r < 6 ? cs[2] : cs[t % 2]; g.fillRect(x0 + i, y0 + j, 1, 1); } };
  madera(0, 0, W, 155, 6, false, ['#5b3f25', '#523822', '#47301c', '#2e1f12']);
  madera(0, 155, W, H - 155, 5, true, ['#3f2a17', '#3a2615', '#2f1f11', '#22160c']);
  g.fillStyle = 'rgba(0,0,0,.35)'; g.fillRect(0, 150, W, 5);
  for (const y of [95, 142]) { madera(250, y, 130, 5, 32, true, ['#8a6236', '#7d5830', '#6c4b28', '#4a321b']); g.fillStyle = '#2e1f12'; g.fillRect(250, y + 5, 130, 1); g.fillStyle = '#4a321b'; g.fillRect(254, y + 5, 2, 5); g.fillRect(374, y + 5, 2, 5); }
  madera(150, 150, 85, 6, 20, true, ['#8a6236', '#7d5830', '#6c4b28', '#4a321b']);
  g.fillStyle = '#4a321b'; g.fillRect(156, 156, 4, 24); g.fillRect(225, 156, 4, 24);
  g.fillStyle = 'rgba(255,190,110,.10)'; g.beginPath(); g.ellipse(192, 120, 70, 45, 0, 0, Math.PI * 2); g.fill(); }
const capa = document.createElement('div'); capa.className = 'zonas'; escena.append(capa);
placasDiv.style.cssText += ';position:absolute;inset:0;pointer-events:none';

// ---------- planetas en 2D: un círculo de pixeles con los colores del bloque ----------
const COLOR = {pasto: ['#60a03c', '#7a5638'], nieve: ['#f0f6fc', '#7a5638'], nether: ['#702828', '#ff7814'], amatista: ['#8856c8', '#5a3290'],
  desierto: ['#e2ce8c', '#ceb06e'], oceano: ['#2c5cc8', '#50968c'], end: ['#dedea0', '#1c1228']};
const cachePl = new Map();
function planeta2d(m) {
  const d = diseño(m), k = d.sup + d.tinte + d.forma;
  if (!cachePl.has(k)) {
    const n = 12, c = document.createElement('canvas'); c.width = c.height = n; const x = c.getContext('2d'), [a, b] = COLOR[d.sup] || COLOR.pasto;
    for (let i = 0; i < n; i++) for (let j = 0; j < n; j++) {
      const dx = i - n / 2 + .5, dy = j - n / 2 + .5;
      if (d.forma !== 'cubo' && dx * dx + dy * dy > (n / 2) ** 2) continue;
      x.fillStyle = (i * 7 + j * 13) % 5 === 0 || j > n * .7 ? b : a; x.fillRect(i, j, 1, 1);
    }
    if (d.tinte) { x.globalCompositeOperation = 'multiply'; x.fillStyle = d.tinte; x.fillRect(0, 0, n, n); x.globalCompositeOperation = 'destination-in'; x.drawImage(c, 0, 0); }
    x.globalCompositeOperation = 'source-over'; x.fillStyle = 'rgba(0,0,0,.28)'; for (let i = 0; i < n; i++) for (let j = 0; j < n; j++) if (i + j > n * 1.35 && x.getImageData(i, j, 1, 1).data[3]) x.fillRect(i, j, 1, 1);
    cachePl.set(k, c.toDataURL());
  }
  return cachePl.get(k);
}

// ---------- encaje de la foto (object-fit: cover) ----------
let modo = '', pos = {s: 1, ox: 0, oy: 0};
const aPx = ([x, y]) => [pos.ox + x * pos.s, pos.oy + y * pos.s];
function ubicar() {
  const W = escena.clientWidth, H = escena.clientHeight; if (!W || !H) return;
  if (!modo) { modo = 'h'; armarZonas(); pintar(); }
  const z = Z, s = Math.min(W / z.w, H / z.h); pos = {s, ox: (W - z.w * s) / 2, oy: (H - z.h * s) / 2};
  Object.assign(foto.style, {left: pos.ox + 'px', top: pos.oy + 'px', width: z.w * s + 'px', height: z.h * s + 'px'});
  for (const el of capa.querySelectorAll('[data-r]')) { const [x0, y0, x1, y1] = JSON.parse(el.dataset.r), [a, b] = aPx([x0, y0]), [c, d] = aPx([x1, y1]); Object.assign(el.style, {left: a + 'px', top: b + 'px', width: (c - a) + 'px', height: (d - b) + 'px'}); }
  for (const el of escena.querySelectorAll('[data-p]')) { const [a, b] = aPx(JSON.parse(el.dataset.p)); el.style.left = a + 'px'; el.style.top = b + 'px'; }
  escalonar();
  const pl = capa.querySelector('.planeta-2d'); if (pl) pl.style.width = pl.style.height = Math.round(115 * pos.s) + 'px';
}
new ResizeObserver(ubicar).observe(escena);

// placas en dos alturas alternadas, sin pisarse (igual que en el 3D)
function escalonar() {
  const ps = [...placasDiv.querySelectorAll('.placa')].map(b => ({b, x: parseFloat(b.style.left), f: b.dataset.fila}));
  for (const f of ['0', '1']) {
    const fila = ps.filter(p => p.f === f).sort((a, b) => a.x - b.x);
    fila.forEach((p, i) => { const o = [fila[i - 2], fila[i + 2]].filter(Boolean).map(q => Math.abs(q.x - p.x)); p.b.style.maxWidth = Math.max(48, Math.min(220, o.length ? Math.min(...o) - 6 : 220)) + 'px'; p.b.style.transform = `translate(-50%,${(i % 2) * (modo === 'v' ? 15 : 17)}px)`; });
  }
}
let figuraCanvas = null, nombreJug = null;
function armarZonas() {
  const z = Z; capa.replaceChildren();
  for (const o of z.objetos) {
    const b = document.createElement('button'); b.type = 'button'; b.className = 'zona obj'; b.dataset.r = JSON.stringify(o.r); b.setAttribute('aria-label', `${o.nombre}: ${o.que}`);
    b.innerHTML = `<b>${esc(o.que)}</b><small>${esc(o.nombre)}</small>`;
    b.onclick = () => o.k === 'banco_planos' ? TH().panelPlanos('nuevo') : TH().abrirAjuste(o.panel);
    capa.append(b);
  }
  const j = document.createElement('button'); j.type = 'button'; j.className = 'zona jug'; j.dataset.r = JSON.stringify(z.jugador); j.setAttribute('aria-label', 'Tu cuenta y skin');
  nombreJug = document.createElement('span'); nombreJug.className = 'etiqueta-mc jugador'; j.append(nombreJug);
  if (figuraCanvas) j.prepend(figuraCanvas);
  j.onclick = () => TH().abrirAjuste('cuenta'); capa.append(j);
  const pl = document.createElement('img'); pl.className = 'planeta-2d'; pl.alt = ''; pl.dataset.p = JSON.stringify([z.mesa[0], z.mesa[1] - 20]); capa.append(pl);
  z.palancas.forEach((p, i) => { const b = document.createElement('button'); b.type = 'button'; b.className = 'btn chico pal'; b.dataset.p = JSON.stringify(p); b.textContent = i ? '▶' : '◀'; b.setAttribute('aria-label', i ? 'Girar la estantería hacia adelante' : 'Girar la estantería hacia atrás'); b.onclick = () => girar(i ? 1 : -1); capa.append(b); });
}

// ---------- pintar (lo llama la app cada vez que cambia algo) ----------
const POR = 8; let grupos = 1;
function pintar() {
  if (!modo) return;
  const p = TH().protagonista(), lista = TH().mundosVisibles().filter(m => m !== p), z = Z;
  grupos = Math.max(1, Math.ceil((lista.length + 1) / POR)); TH().pagina = Math.min(Math.max(0, TH().pagina), grupos - 1);
  const placas = z.slots.map((xy, i) => {
    const k = TH().pagina * POR + i, m = lista[k] || null, nuevo = k === lista.length; if (!m && !nuevo) return null;
    const b = document.createElement('button'); b.type = 'button'; b.className = 'placa' + (modo === 'v' ? ' chica' : ''); b.dataset.p = JSON.stringify(xy); b.dataset.fila = i < 4 ? 0 : 1; b.style.pointerEvents = 'auto';
    b.style.transform = 'translate(-50%,0)';
    if (m) { const [cl] = TH().txtEstado(m); b.innerHTML = `<img class="mini" alt="" src="${planeta2d(m)}"><span class="est ${cl} estado"></span>${esc(m.nombre)}<span class="amigos">${m.amigos.length ? ' · ' + m.amigos.length : ''}</span>`; b.onclick = () => TH().cambiarProtagonista(m); }
    else { b.textContent = '+ Nuevo mundo'; b.onclick = () => TH().panelPlanos('nuevo'); }
    return b;
  }).filter(Boolean);
  placasDiv.replaceChildren(...placas);
  for (const b of capa.querySelectorAll('.pal')) b.hidden = grupos < 2;
  const pl = capa.querySelector('.planeta-2d');
  if (p) { const [cl, tt] = TH().txtEstado(p); cartel.innerHTML = `<b><span class="est ${cl}"></span>${esc(p.nombre)}</b><small>${esc(tt)}</small>`; cartel.hidden = false; cartel.onclick = () => TH().elegir(p); cartel.dataset.p = JSON.stringify([z.mesa[0], z.mesa[1] + 90 * z.h / 900]); cartel.style.transform = 'translate(-50%,0)'; pl.src = planeta2d(p); pl.hidden = false; }
  else { cartel.hidden = true; pl.hidden = true; }
  if (nombreJug) nombreJug.textContent = TH().nick ? TH().nick() : 'Vos';
  ubicar();
}
function girar(dir) { if (grupos < 2) return; TH().sonidoEngranajes(); TH().pagina = (TH().pagina + dir + grupos) % grupos; pintar(); }
$('#girar-atras').onclick = () => girar(-1); $('#girar-adelante').onclick = () => girar(1);
addEventListener('keydown', e => { if (TH().panelAbierto || /INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName)) return; if (e.key === 'ArrowLeft') girar(-1); if (e.key === 'ArrowRight') girar(1); });

// ---------- skin: la figura de frente en la zona del jugador ----------
function ponerSkin(src) {
  const usar = img => { const c = figura(img); c.className = 'figura'; c.setAttribute('aria-hidden', 'true'); if (figuraCanvas) figuraCanvas.replaceWith(c); else capa.querySelector('.jug')?.prepend(c); figuraCanvas = c; };
  if (src == null || typeof src === 'number') { usar(pintarSkin(src || 0)); return; }
  const img = new Image(); img.onload = () => usar(img); img.src = src;
}
function cabeza(src) {   // cara de la skin (con la capa de arriba) en un canvas de 8x8
  const c = document.createElement('canvas'); c.width = c.height = 8; const x = c.getContext('2d');
  const dib = i => { x.drawImage(i, 8, 8, 8, 8, 0, 0, 8, 8); x.drawImage(i, 40, 8, 8, 8, 0, 0, 8, 8); };
  if (typeof src === 'string') { const i = new Image(); i.onload = () => dib(i); i.src = src; } else dib(pintarSkin(src || 0));
  return c;
}

ubicar(); ponerSkin(TH().skin ? TH().skin() : 0); pintar();
cargando.hidden = true;
const nada = () => {};
window.escena3d = {liviano: true, pintar, girar, banco: nada, enfocar: nada, ponerSkin, cabeza, pedir: nada, planetasGiran: nada,
  opciones: OPCIONES, tintes: TINTES, coloresAnillo: COLORES_ANILLO, diseño,
  get objetos() { return Z.objetos.map(({k, nombre, que, panel}) => ({k, nombre, que, panel})); },
  etiquetas(v) { escena.classList.toggle('con-etiquetas', !!v); },
  hora(v) { foto.style.filter = {0: 'brightness(1.12)', 2: 'brightness(.7) saturate(.9)'}[v] || ''; },
  get fps() { return 0; }, get cuadros() { return 0; }, debug: {Z}};
