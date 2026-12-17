// Prueba de calidad del taller 3D (Tellurion) contra una Treehouse abierta con depuración remota.
// Uso: node herramientas/probar-taller.mjs [carpeta-capturas]   (WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--remote-debugging-port=9333)
// Falla (exit 1) si: hay más de QUEMADO % de píxeles blancos quemados, faltan texturas de Minecraft,
// la estantería queda vacía teniendo mundos, no está el planeta de la mesa, o "Nuevo mundo" no lleva la cámara a la mesa.
import {writeFileSync, mkdirSync} from 'node:fs';
const PUERTO = process.env.PUERTO || 9333, QUEMADO = 1.5, SALIDA = process.argv[2] || '';
const TAMAÑOS = [[1920, 1040, 'maximizada'], [1280, 720, 'chica'], [1920, 1080, 'pantalla-completa']];
const espera = ms => new Promise(r => setTimeout(r, ms));
const pag = (await (await fetch(`http://127.0.0.1:${PUERTO}/json`)).json()).find(p => p.type === 'page');
const ws = new WebSocket(pag.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
let id = 0; const pend = {}; ws.onmessage = m => { const d = JSON.parse(m.data); if (d.id && pend[d.id]) { pend[d.id](d); delete pend[d.id]; } };
const cmd = (method, params = {}) => new Promise(r => { const i = ++id; pend[i] = r; ws.send(JSON.stringify({id: i, method, params})); });
const ev = async e => { const r = (await cmd('Runtime.evaluate', {expression: e, awaitPromise: true, returnByValue: true})).result; if (r?.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || 'error'); return r?.result?.value; };
if (SALIDA) mkdirSync(SALIDA, {recursive: true});

// en la página: render despierto (la copia escondida no tiene foco), medir quemado del lienzo y revisar la escena
await ev(`window.TH_DORMIR = () => false; window.TH_FPS = () => 0; 1`);
const revisar = `(async () => {
  const e = window.escena3d, d = e?.debug, z = ms => new Promise(r => setTimeout(r, ms));
  if (!e || e.liviano) return {modo: 'liviano'};
  e.pedir(); await z(1500);
  d.composer.render(); const cv = d.renderer.domElement, w = 480, h = Math.round(480 * cv.height / cv.width);
  const c2 = document.createElement('canvas'); c2.width = w; c2.height = h; const x = c2.getContext('2d'); x.drawImage(cv, 0, 0, w, h);
  const px = x.getImageData(0, 0, w, h).data; let q = 0; for (let i = 0; i < px.length; i += 4) if (px[i] > 248 && px[i + 1] > 248 && px[i + 2] > 248) q++;
  const mundos = window.TH.mundosVisibles(), p = window.TH.protagonista(), otros = mundos.filter(m => m !== p);
  const llenos = d.slots.filter(s => s.mundo).length, conTel = d.slots.filter(s => s.mundo && s.tel && s.tel.parent && s.tel.visible).length;
  return {modo: '3d', quemado: +(q / (w * h) * 100).toFixed(2), faltan: d.faltan(), mundos: mundos.length, otros: otros.length, llenos, conTel, prot: !!p, protEnMesa: !p || !!d.prot};
})()`;
const fallas = [];
for (const [w, h, nombre] of TAMAÑOS) {
  await cmd('Emulation.setFocusEmulationEnabled', {enabled: true});
  await cmd('Emulation.setDeviceMetricsOverride', {width: w, height: h, deviceScaleFactor: 1, mobile: false}); await espera(2500);
  const r = await ev(revisar), et = `${nombre} ${w}x${h}`;
  console.log(et, JSON.stringify(r));
  if (r.modo !== '3d') { fallas.push(`${et}: está en modo liviano`); continue; }
  if (r.quemado > QUEMADO) fallas.push(`${et}: ${r.quemado}% de píxeles quemados (máx ${QUEMADO}%)`);
  if (r.faltan.length) fallas.push(`${et}: texturas que no cargaron: ${r.faltan.join(', ')}`);
  if (r.otros > 0 && r.conTel === 0) fallas.push(`${et}: estantería vacía con ${r.otros} mundos`);
  if (r.llenos !== r.conTel) fallas.push(`${et}: ${r.llenos - r.conTel} lugares de la estantería sin planetario`);
  if (!r.protEnMesa) fallas.push(`${et}: falta el planetario de la mesa`);
  if (SALIDA) { const s = await cmd('Page.captureScreenshot', {format: 'png'}); writeFileSync(`${SALIDA}/taller-${nombre}.png`, Buffer.from(s.result.data, 'base64')); }
}
// "Nuevo mundo": la cámara tiene que ir a la mesa del relojero con la vista previa
const nuevo = await ev(`(async () => { const z = ms => new Promise(r => setTimeout(r, ms)); document.querySelector('#b-nuevo').click(); await z(1600);
  const d = escena3d.debug; return {foco: d.foco, previa: !!d.scene.children.find(o => o.userData?.tren && o.visible && o.scale.x > .05), panel: !!document.querySelector('.tl-aspecto'),
  mesa: ['#tl-nom', '#tl-mc', '[data-cg]', '#tl-crear', '[data-mt="pack"]', '[data-mt="importar"]'].every(q => document.querySelector(q))}; })()`);
console.log('nuevo mundo', JSON.stringify(nuevo));
if (nuevo.foco !== 'banco_planos' || !nuevo.previa || !nuevo.panel || !nuevo.mesa) fallas.push('"Nuevo mundo" no lleva a la mesa del relojero con la vista previa y sus opciones');
if (SALIDA) { const s = await cmd('Page.captureScreenshot', {format: 'png'}); writeFileSync(`${SALIDA}/taller-nuevo-mundo.png`, Buffer.from(s.result.data, 'base64')); }
await ev(`document.querySelector('.panel [data-close]')?.click(); document.body.dispatchEvent(new KeyboardEvent('keydown', {key: 'Escape', bubbles: true})); 1`);
// cero mundos: la estantería muestra "+ Nuevo mundo" y nada se rompe
const cero = await ev(`(async () => { const z = ms => new Promise(r => setTimeout(r, ms)), T = window.TH, a = T.mundosVisibles, b = T.protagonista;
  T.mundosVisibles = () => []; T.protagonista = () => null; try { await escena3d.pintar(); await z(800); const d = escena3d.debug;
  return {nuevo: d.slots.some(s => s.nuevo), prot: !!d.prot}; } finally { T.mundosVisibles = a; T.protagonista = b; await escena3d.pintar(); } })()`);
console.log('cero mundos', JSON.stringify(cero));
if (!cero.nuevo || cero.prot) fallas.push('con cero mundos la estantería no ofrece "+ Nuevo mundo" o queda un planeta en la mesa');
// 100 mundos con nombres largos: la estantería llena, la palanca pasa de página y nada se rompe
await cmd('Emulation.setDeviceMetricsOverride', {width: 1920, height: 1040, deviceScaleFactor: 1, mobile: false}); await espera(1500);
const cien = await ev(`(async () => { const z = ms => new Promise(r => setTimeout(r, ms)), T = window.TH, a = T.mundosVisibles, b = T.protagonista, r = a();
  if (!r.length) return {sin: true};
  const L = Array.from({length: 100}, (_, i) => ({...r[0], id: 'prueba-' + i, nombre: i % 3 ? 'Mundo ' + i : 'El servidor de supervivencia con un nombre larguísimo ' + i, amigos: []}));
  T.mundosVisibles = () => L; T.protagonista = () => L[0];
  try { await escena3d.pintar(); await z(2500); const d = escena3d.debug, uno = d.slots.filter(s => s.mundo && s.tel).length;
    d.palancas[1].userData.hit.userData.accion(); await z(2500); const dos = d.slots.filter(s => s.mundo && s.tel).length;
    return {pag1: uno, pag2: dos, faltan: d.faltan()}; }
  finally { T.mundosVisibles = a; T.protagonista = b; T.pagina = 0; await escena3d.pintar(); } })()`);
console.log('100 mundos', JSON.stringify(cien));
if (!cien.sin && (cien.pag1 !== 8 || cien.pag2 !== 8)) fallas.push(`con 100 mundos la estantería no se llena (${cien.pag1} y ${cien.pag2} de 8)`);
// traductor: textos y cartelitos (title/aria-label) con las palabras de Tellurion, sin tocar nombres puestos por el usuario
const trad = await ev(`(async () => { const z = ms => new Promise(r => setTimeout(r, ms)), dec = window.__telDec, P = window.__bosque.packs;
  if (!dec) return {sin: true}; P.lista().push({name: 'Mi casa del bosque', ver: 'NeoForge 1.21.1', mods: []});
  const b = document.createElement('button'); b.title = 'Abrir esta casa en Treehouse'; b.setAttribute('aria-label', 'Borrar la casa'); document.body.append(b); await z(50);
  const r = {texto: dec('Abrir esta casa en Treehouse'), nombre: dec('Jugar a Mi casa del bosque'), title: b.title, aria: b.getAttribute('aria-label')};
  b.remove(); P.lista().pop(); return r; })()`);
console.log('traductor', JSON.stringify(trad));
if (trad.sin || trad.texto !== 'Abrir este mundo en Tellurion' || trad.nombre !== 'Jugar a Mi casa del bosque' || trad.title !== 'Abrir este mundo en Tellurion' || trad.aria !== 'Borrar el mundo')
  fallas.push('el traductor no cubre title/aria-label o cambia nombres puestos por el usuario');
// paneles del recorrido: Java y memoria, Novedades (actualizar la app ahí mismo) y Modpacks (importar / actualizar todo)
const paneles = {java: '#tl-ram,#tl-nuevo', novedades: '#tl-updt', mods: '#mp-importar'};
for (const [k, sel] of Object.entries(paneles)) {
  const r = await ev(`(async () => { const z = ms => new Promise(r => setTimeout(r, ms)); window.TH.abrirAjuste('${k}'); await z(1800);
    const p = window.__bosque.panel; return {abierto: !!p, tiene: !!(p && p.querySelector('${sel}')), texto: p ? p.innerText.slice(0, 80) : ''}; })()`);
  console.log('panel ' + k, JSON.stringify(r));
  if (!r.abierto || !r.tiene) fallas.push(`el panel "${k}" no abre o le falta ${sel}`);
  if (SALIDA) { const s = await cmd('Page.captureScreenshot', {format: 'png'}); writeFileSync(`${SALIDA}/panel-${k}.png`, Buffer.from(s.result.data, 'base64')); }
  await ev(`window.__bosque.closePanel(); 1`); await espera(600);
}
await cmd('Emulation.clearDeviceMetricsOverride'); await cmd('Emulation.setFocusEmulationEnabled', {enabled: false}); ws.close();
if (fallas.length) { console.log('FALLÓ:\n- ' + fallas.join('\n- ')); process.exit(1); }
console.log('OK: el taller pasa la prueba de calidad'); process.exit(0);
