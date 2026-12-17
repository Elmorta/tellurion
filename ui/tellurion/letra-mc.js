// La letra de Minecraft, armada en el momento con los mapas de bits del propio juego (client.jar: font/include/default.json
// y textures/font/*.png; no vienen en Tellurion). Cada pixel encendido es un cuadrado; opentype.js (MIT) arma la fuente.
// Va en títulos, botones y etiquetas (--f-pixel); el texto largo sigue en Atkinson Hyperlegible. Sin jar queda Pixelify Sans.
import {Font, Glyph, Path} from './vendor/opentype/opentype.min.mjs';

const inv = window.__TAURI__?.core?.invoke;
const U = 128;                                   // 1 pixel de la letra = 128 unidades (em de 1024 = 8 pixeles)
const QUIERO = c => c <= 0x24f || (c >= 0x2000 && c <= 0x206f) || c === 0x20ac;   // latín, acentos y puntuación
const tex = id => { const [ns, p] = id.includes(':') ? id.split(':') : ['minecraft', id]; return `assets/${ns}/textures/${p}`; };
const cargar = src => new Promise(ok => { const i = new Image(); i.onload = () => ok(i); i.onerror = () => ok(null); i.src = src; });

async function armar() {
  const [def] = await inv('mc_leer', {rutas: ['assets/minecraft/font/include/default.json']});
  if (!def) return null;
  const provs = JSON.parse(def).providers.filter(p => p.type === 'bitmap');
  const imgs = await inv('mc_leer', {rutas: provs.map(p => tex(p.file))});
  const glifos = [new Glyph({name: '.notdef', unicode: 0, advanceWidth: 6 * U, path: new Path()}),
    new Glyph({name: 'space', unicode: 32, advanceWidth: 4 * U, path: new Path()})];
  const hechos = new Set([0, 32]);
  for (let k = 0; k < provs.length; k++) {           // como en el juego: el primero que tiene el carácter gana
    const p = provs[k], img = imgs[k] && await cargar(imgs[k]); if (!img) continue;
    const filas = p.chars.map(f => Array.from(f)), cols = filas[0].length;
    const cw = img.width / cols, ch = img.height / filas.length, alto = p.height ?? 8, s = alto / ch, asc = p.ascent;
    const cv = document.createElement('canvas'); cv.width = img.width; cv.height = img.height;
    const g = cv.getContext('2d', {willReadFrequently: true}); g.drawImage(img, 0, 0);
    const px = g.getImageData(0, 0, img.width, img.height).data, on = (x, y) => px[(y * img.width + x) * 4 + 3] > 0;
    filas.forEach((fila, r) => fila.forEach((car, c) => {
      const cp = car.codePointAt(0); if (!cp || hechos.has(cp) || !QUIERO(cp)) return;
      const x0 = c * cw, y0 = r * ch; let ancho = 0;
      for (let x = cw - 1; x >= 0 && !ancho; x--) for (let y = 0; y < ch; y++) if (on(x0 + x, y0 + y)) { ancho = x + 1; break; }
      const path = new Path();
      for (let y = 0; y < ch; y++) for (let x = 0; x < ancho; x++) {
        if (!on(x0 + x, y0 + y)) continue;
        let x2 = x; while (x2 + 1 < ancho && on(x0 + x2 + 1, y0 + y)) x2++;   // una tira por fila
        const L = x * s * U, R = (x2 + 1) * s * U, T = (asc - y * s) * U, B = (asc - (y + 1) * s) * U;
        path.moveTo(L, B); path.lineTo(R, B); path.lineTo(R, T); path.lineTo(L, T); path.close();
        x = x2;
      }
      glifos.push(new Glyph({name: 'u' + cp.toString(16), unicode: cp, advanceWidth: (Math.round(ancho * s) + 1) * U, path}));
      hechos.add(cp);
    }));
  }
  if (glifos.length < 90) return null;
  return new Font({familyName: 'Minecraft del juego', styleName: 'Regular', unitsPerEm: 8 * U, ascender: 8 * U, descender: -2 * U, glyphs: glifos}).toArrayBuffer();
}

export async function cargarLetra(n = 0) {
  if (!inv) return false;
  let buf = null; try { buf = await armar(); } catch (e) { console.warn('letra del juego', e); }
  if (!buf) { if (n < 90) setTimeout(() => cargarLetra(n + 1), 4000); return false; }   // el jar todavía se está bajando
  const f = new FontFace('Minecraft del juego', buf, {weight: '100 900'});   // un solo peso para todo: sin negrita falsa
  await f.load(); document.fonts.add(f); document.body.classList.add('letra-mc'); return true;
}
