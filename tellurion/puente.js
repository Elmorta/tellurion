// Tellurion dentro de Treehouse: traduce las casas del bosque (lógica real) a mundos del taller del relojero
// y cada objeto del taller a un panel real. El bosque se arma igual (ui/arranque.js) y avisa con 'th-bosque'.
const listo = () => window.__bosque ? Promise.resolve(window.__bosque) : new Promise(r => addEventListener('th-bosque', () => r(window.__bosque), {once: true}));
const B = await listo();
const $ = s => document.querySelector(s);
const guarda = (k, v) => { try { if (v === undefined) return localStorage.getItem(k); if (v === null) localStorage.removeItem(k); else localStorage.setItem(k, v); } catch (e) {} return null; };

// ---------- mundos: una casa con algo adentro es un planeta ----------
const BIOMAS = ['pasto', 'nieve', 'nether', 'amatista', 'desierto', 'oceano', 'end'];
const hash = t => { let h = 0; for (const c of String(t)) h = (h * 31 + c.charCodeAt(0)) >>> 0; return h; };
const cache = new Map();   // id de casa -> mundo (mismo objeto mientras exista, así el taller no rearma de más)
function mundoDe(h) {
  const c = h.casa, id = c.id, yo = String(B.jugador).toLowerCase(), run = B.RUN[id];
  let m = cache.get(id); if (!m) { m = {id}; cache.set(id, m); }
  const estado = run && run.activo ? 'prendido' : h.state !== 'built' ? 'dormido' : h.kind === 'solo' || h.kind === 'pack' ? 'apagado' : h.online ? 'prendido' : h.dormido || h.calor ? 'dormido' : 'apagado';
  let d = null; try { d = JSON.parse(guarda('tel-diseño-' + id) || 'null'); } catch (e) {}
  Object.assign(m, {h, nombre: h.name || 'Casa', tipo: h.kind === 'solo' ? 'Mundo' : h.kind === 'pack' ? 'Pack' : 'Server', estado,
    amigos: (h.nombres || []).filter(n => String(n).toLowerCase() !== yo), planeta: (d && d.sup) || BIOMAS[hash(id) % BIOMAS.length], diseño: d || undefined});
  return m;
}
const casas = () => B.houses.filter(h => h.casa);
const ORDEN = 'tel-orden';   // el de la mesa va primero; el resto en el orden de los árboles
function mundosVisibles() {
  if (diseñoNuevo) { const h = casas().find(h => !diseñoNuevo.antes.has(h.casa.id)); if (h) { guarda('tel-diseño-' + h.casa.id, JSON.stringify(diseñoNuevo.d)); guarda(ORDEN, h.casa.id); diseñoNuevo = null; } }
  const l = casas().map(mundoDe), p = guarda(ORDEN);
  const i = l.findIndex(m => m.id === p); if (i > 0) l.unshift(...l.splice(i, 1));
  return l;
}
const protagonista = () => mundosVisibles()[0] || null;
function cambiarProtagonista(m) { guarda(ORDEN, m.id); pintarBarra(); B.enfocar(m.h.i); E3()?.pintar(); elegir(m); }
function elegir(m) {
  const h = m.h; B.enfocar(h.i);
  if (h.state === 'building' && h.casa) { B.abrirObra(h); return; }
  if (h.state === 'built') B.openHouse(h);
}
function txtEstado(m) {
  const h = m.h, run = B.RUN[m.id];
  if (run && run.activo) return ['jugando', 'Estás jugando'];
  if (h.state === 'building') return ['', h.paso || 'Construyendo…'];
  if (h.kind === 'solo') return ['', h.linea || 'Mundo propio'];
  if (h.kind === 'pack') return ['', h.linea || h.ver || 'Pack'];
  if (h.online) return ['prendido', !+h.jug ? 'sin nadie adentro' : +h.slots > 0 ? `${+h.jug}/${+h.slots} conectados` : `${+h.jug} ${+h.jug === 1 ? 'conectado' : 'conectados'}`];
  if (h.dormido) return ['dormido', 'Dormido: se despierta al entrar'];
  if (h.calor) return ['dormido', 'Prendiéndose…'];
  return ['', h.pingado ? 'Apagado: pedile al dueño que lo prenda' : 'Mirando si está prendido…'];
}
function colorDeNombre(n) { let h = 0; for (let i = 0; i < n.length; i++) h = (h * 31 + n.charCodeAt(i)) >>> 0; return `hsl(${h % 360},70%,55%)`; }

// ---------- objetos del taller -> paneles reales de Treehouse ----------
const E3 = () => window.escena3d;
const pestaña = (h, id) => { B.openHouse(h); const b = B.panel && B.panel.querySelector('#' + id); if (b) b.click(); };
// usa el mundo de la mesa; si todavía se arma, el primero que esté listo; si no hay, dice qué hacer
function conMundo(fn) {
  const m = protagonista(), h = m && m.h.state === 'built' ? m.h : casas().find(x => x.state === 'built');
  if (h) return fn(h);
  B.toast(casas().length ? 'Tu mundo todavía se está armando: esperá a que termine (lo dice su cartel) y probá de nuevo.' : 'Todavía no tenés mundos: tocá "Nuevo mundo", abajo, para armar el primero.', 6000);
}
const inv = (c, a) => window.__TAURI__.core.invoke(c, a);
function abrirAjuste(k) {
  const e = E3(); if (e && k !== 'planos') { e.banco(false); }
  if (k === 'cuenta') return B.openMe();
  if (k === 'planos') return nuevoMundo();
  if (k === 'java') return javaYMemoria();                          // la memoria de todos los mundos en un lugar; Java lo baja solo
  if (k === 'graficos') return conMundo(h => pestaña(h, 'look'));     // shaders, Distant Horizons, FPS
  if (k === 'novedades') return actualizaciones();
  if (k === 'espacio') return B.espacio();
  if (k === 'revisar') return conMundo(h => pestaña(h, 'chk'));
  if (k === 'rendimiento') return rendimiento();
  if (k === 'apariencia') return conMundo(h => apariencia(mundoDe(h)));
  if (k === 'mods') return abrirModpacks();
}
function actualizaciones() {
  const con = casas().filter(h => h.state === 'built' && h.kind !== 'solo');
  const el = B.openPanel(B.head('Novedades', 'Actualizaciones de la app y de tus mundos') + `<div class="choices">
    <button class="choice" data-a="th"><div><b>Tellurion ${B.esc(B.REAL.version || '')}</b><span id="tl-updt">Tocá para ver si hay una versión nueva.</span></div></button>
    ${con.map(h => `<button class="choice" data-h="${h.i}"><div><b>${B.esc(h.name)}</b><span>${B.esc(h.ver || '')} · ver si el pack tiene cambios</span></div></button>`).join('')}</div>`, '', 'house');
  // la app se busca y se instala acá mismo (sin pasar por la cuenta)
  let nueva = null; const bt = el.querySelector('[data-a="th"]'), tx = el.querySelector('#tl-updt');
  bt.onclick = async () => {
    if (bt.disabled) return; bt.disabled = true;
    if (nueva) {
      tx.textContent = `Bajando la ${nueva.version}… Cuando termina, la app se cierra y vuelve sola.`;
      try { await inv('instalar_actualizacion'); } catch (e) { tx.textContent = `No se pudo instalar: ${e}. Revisá la conexión y tocá de nuevo.`; bt.disabled = false; }
      return;
    }
    tx.textContent = 'Fijándome…';
    try {
      const v = await inv('buscar_actualizacion');
      if (v && v.version) { nueva = v; tx.textContent = `Hay una nueva: la ${v.version}. Es la de Treehouse para todos: al instalarla, este taller vuelve a ser Treehouse. Tocá otra vez para instalarla igual.`; }
      else tx.textContent = 'Tenés la última. No hace falta hacer nada.';
    } catch (e) { tx.textContent = String(e).includes('sin-repo') ? 'Todavía no hay de dónde bajar versiones nuevas.' : `No pude fijarme: ${e}. Revisá la conexión y tocá de nuevo.`; }
    bt.disabled = false;
  };
  el.querySelectorAll('[data-h]').forEach(b => b.onclick = () => pestaña(B.houses[+b.dataset.h], 'upd'));
}
// cofre: Java y memoria. Java no se instala a mano; la memoria de cada mundo se cambia acá mismo, sin abrir el mundo
async function javaYMemoria() {
  const ram = +B.REAL.ram || 8, max = Math.max(4, ram - 2), L = casas().filter(h => h.state === 'built');
  const el = B.openPanel(B.head('Cofre', 'Java y memoria') + `
    <p class="lead">Java no hace falta instalarlo: se baja solo el que pide cada mundo.</p>
    <div class="set"><b>Tu compu</b><p>${ram} GB de RAM. Más de ${Math.max(3, ram - 4)} GB para un mundo le saca aire a Windows.</p></div>
    ${L.length ? '<label class="lbl">Memoria de cada mundo</label><div id="tl-ram"><p class="lead">Leyendo los ajustes…</p></div><p class="tiny">Se usa la próxima vez que abras el mundo.</p>'
      : '<p class="lead">Todavía no tenés mundos.</p><div class="choices"><button class="choice" id="tl-nuevo"><div><b>Crear mi primer mundo</b><span>Después volvé acá para darle memoria.</span></div></button></div>'}`, '', 'house');
  const nv = el.querySelector('#tl-nuevo'); if (nv) nv.onclick = () => nuevoMundo();
  if (!L.length) return;
  const cfg = await Promise.all(L.map(h => inv('casa_config', {id: h.casa.id}).catch(() => ({}))));
  const zona = el.querySelector('#tl-ram'); if (!zona || !el.isConnected) return;
  const txt = (h, v) => v ? `${v} GB de ${ram}` : h.kind === 'solo' || h.kind === 'pack' ? 'Automática' : 'La que pide el servidor';
  zona.innerHTML = L.map((h, i) => { const v = +(cfg[i] || {}).ramGB || 0;
    return `<div class="set" data-i="${i}"><b>${B.esc(h.name)}</b><span class="tl-ramv">${txt(h, v)}</span>
      <input type="range" min="2" max="${max}" step="1" value="${v || Math.min(6, max)}" aria-label="Memoria para ${B.esc(h.name)}">
      <p><button type="button" class="lnkb" data-auto>Automática</button> · <button type="button" class="lnkb" data-mas>Más ajustes de este mundo</button></p></div>`; }).join('');
  const guardar = (h, v, fila) => inv('casa_ajustes', {id: h.casa.id, cambios: {ramGB: v}})
    .then(() => { fila.querySelector('.tl-ramv').textContent = txt(h, v); })
    .catch(e => B.toast(`No se pudo guardar la memoria de ${h.name}: ${e}. Probá de nuevo.`, 6000));
  zona.querySelectorAll('[data-i]').forEach(fila => { const h = L[+fila.dataset.i], r = fila.querySelector('input');
    r.oninput = () => { fila.querySelector('.tl-ramv').textContent = txt(h, +r.value); };
    r.onchange = () => guardar(h, +r.value, fila);
    fila.querySelector('[data-auto]').onclick = () => guardar(h, 0, fila);
    fila.querySelector('[data-mas]').onclick = () => pestaña(h, 'cfg'); });
}
function rendimiento() {
  const gira = guarda('oc-gira') !== '0';
  const el = B.openPanel(B.head('Reloj de pie', 'Rendimiento') + `
    <div class="set"><b>Sonidos del taller</b><button class="lever ${guarda('oc-sonido') !== '0' ? 'on' : ''}" id="tl-son" aria-label="Sonidos del taller"></button><p>El tic-tac del reloj y los engranajes de la estantería, bajito.</p></div>
    <div class="set"><b>Planetas que giran</b><button class="lever ${gira ? 'on' : ''}" id="tl-gira" aria-label="Planetas que giran"></button><p>Apagado, el taller no dibuja nada mientras no lo tocás.</p></div>
    <div class="choices"><button class="choice" id="tl-me"><div><b>Correrme mientras jugás</b><span>La app se esconde y no gasta mientras jugás. Está en tu cuenta.</span></div></button>
    <button class="choice" id="tl-look"><div><b>FPS, shaders y chunks</b><span>Del mundo que está en la mesa.</span></div></button></div>`, '', 'house');
  el.querySelector('#tl-son').onclick = ev => { const on = ev.currentTarget.classList.toggle('on'); guarda('oc-sonido', on ? '1' : '0'); if (on) tic(); };
  el.querySelector('#tl-gira').onclick = ev => { const on = ev.currentTarget.classList.toggle('on'); guarda('oc-gira', on ? '1' : '0'); E3()?.planetasGiran(on); };
  el.querySelector('#tl-me').onclick = () => B.openMe();
  el.querySelector('#tl-look').onclick = () => conMundo(h => pestaña(h, 'look'));
}
// caballete: cómo se ve el planeta (solo en el taller, se guarda en esta compu)
function apariencia(m) {
  const e = E3(), O = e?.opciones || {}, d = Object.assign({}, e?.diseño ? e.diseño(m) : {});
  const NOM = e?.nombres || {sup: 'Superficie', forma: 'Forma', anillos: 'Anillos', lunas: 'Lunas', metal: 'Metal', engr: 'Engranajes', pedestal: 'Pedestal'};
  const el = B.openPanel('', '', 'house');
  e?.banco?.(true, d);   // se edita en la mesa del relojero, con la vista previa al lado
  const vigila = new MutationObserver(() => { if (B.panel !== el) { vigila.disconnect(); e?.banco?.(false); } }); vigila.observe(document.body, {childList: true});
  const pintar = () => {
    el.innerHTML = B.head('Caballete', B.esc(m.nombre) + ' · cómo se ve el planeta') + Object.keys(NOM).filter(k => O[k]).map(k => `<label class="lbl">${NOM[k]}</label><div class="row">${O[k].map(([v, t]) => `<button class="btn ${String(d[k]) === String(v) ? 'lamp' : ''}" data-k="${k}" data-v="${B.esc(v)}">${B.esc(t)}</button>`).join('')}</div>`).join('') +
      `<div class="foot"><button class="x" id="tl-orig">Volver al original</button></div>`;
    el.querySelectorAll('[data-close]').forEach(b => b.onclick = () => B.closePanel());
    el.querySelectorAll('[data-k]').forEach(b => b.onclick = () => { d[b.dataset.k] = b.dataset.v; guarda('tel-diseño-' + m.id, JSON.stringify(d)); mundoDe(m.h); e?.banco?.(true, d); e?.pintar(); pintar(); });
    el.querySelector('#tl-orig').onclick = () => { guarda('tel-diseño-' + m.id, null); B.closePanel(); mundoDe(m.h); m.diseño = undefined; e?.pintar(); };
  };
  pintar();
}

// mesa del relojero: crear un mundo = crear su modpack, en un solo panel con la vista previa del tellurion al lado.
// "Crear el mío": planetario, nombre, versión, loader y mods. Las otras pestañas: un pack de Modrinth, importar un archivo
// o traer de otro launcher, y el servidor de un amigo (estas dos usan los pasos de siempre).
let diseñoNuevo = null;   // {d, antes}: se guarda para el primer mundo nuevo que aparezca
const LOADER = {vanilla: 'Vanilla', neoforge: 'NeoForge', fabric: 'Fabric', forge: 'Forge', quilt: 'Quilt'};
const mesa = {tab: 'crear', nombre: '', mc: '', cg: '', mods: [], vers: null, cargs: null, q: '', qp: ''};
const nombreDef = () => ('Mundo de ' + nick()).slice(0, 40);
// "Nuevo mundo" abre el creador de modpacks (tellurion/creador.js); las otras pestañas (pack listo, importar, servidor) siguen acá
async function abrirCreador() {
  const e = E3(); e?.banco?.(false);
  diseñoNuevo = {d: e?.diseño ? e.diseño({}) : {}, antes: new Set(casas().map(h => h.casa.id))};   // el planetario del mundo nuevo
  try { (await import('./creador.js')).abrirCreador(); } catch (err) { console.error('creador', err); B.toast('No pude abrir el creador: ' + (err?.message || err), 6000); }
}
function nuevoMundo(tab) {
  if (typeof tab !== 'string' || tab === 'crear') return abrirCreador();
  const e = E3(), P = B.packs; mesa.tab = tab;
  const el = B.openPanel(B.head('Mesa del relojero', 'Un mundo nuevo y su modpack') + '<div class="tl-mesa mp"></div>', '', 'house');
  el.querySelectorAll('[data-close]').forEach(b => b.onclick = () => B.closePanel());
  const O = e?.opciones || {}, d = e?.diseño ? e.diseño({}) : {}, antes = new Set(casas().map(h => h.casa.id));
  const NOM = e?.nombres || {sup: 'Superficie', forma: 'Forma', anillos: 'Anillos', lunas: 'Lunas', nubes: 'Nubes', metal: 'Metal', engr: 'Engranajes', pedestal: 'Pedestal'};
  diseñoNuevo = {d, antes}; e?.banco?.(true, d);
  const vigila = new MutationObserver(() => { if (B.panel !== el) { vigila.disconnect(); e?.banco?.(false); mundosVisibles(); E3()?.pintar(); } });
  vigila.observe(document.body, {childList: true});
  const z = el.querySelector('.tl-mesa'), esc = B.esc;
  const TABS = [['crear', 'Crear el mío'], ['pack', 'Pack de Modrinth'], ['importar', 'Importar'], ['server', 'Servidor de un amigo']];
  const aspecto = () => { const s = z.querySelector('.tl-aspecto'); if (!s) return;
    s.innerHTML = '<summary class="lbl">Cómo se ve el planetario (forma, superficie, anillos…): la vista previa está en la mesa</summary>' + Object.keys(NOM).filter(k => O[k]).map(k => `<label class="lbl">${NOM[k]}</label><div class="row">${O[k].map(([v, t]) => `<button type="button" class="btn ${String(d[k]) === String(v) ? 'lamp' : ''}" data-tk="${k}" data-v="${esc(v)}">${esc(t)}</button>`).join('')}</div>`).join('');
    s.querySelectorAll('[data-tk]').forEach(b => b.onclick = () => { d[b.dataset.tk] = b.dataset.v; diseñoNuevo = {d, antes}; e?.banco?.(true, d); aspecto(); }); };
  const elegidos = () => { const c = z.querySelector('.tl-elegidos'); if (!c) return; const l = z.querySelector('#tl-nmods'); if (l) l.textContent = `Mods (${mesa.mods.length})`;
    c.innerHTML = mesa.mods.length ? mesa.mods.map(m => `<button type="button" class="btn" data-quitar="${esc(m.slug)}" title="Quitar ${esc(m.t)}">${esc(m.t)} ✕</button>`).join('')
      : '<p class="mp-nota">Todavía ninguno. Buscá abajo y tocá Agregar (o creá el mundo así y sumalos después).</p>';
    c.querySelectorAll('[data-quitar]').forEach(b => b.onclick = () => { mesa.mods = mesa.mods.filter(m => m.slug !== b.dataset.quitar); elegidos(); marcar(); }); };
  const marcar = () => z.querySelectorAll('[data-add]').forEach(b => { const ya = mesa.mods.some(m => m.slug === b.dataset.add); b.disabled = ya; b.textContent = ya ? 'Agregado ✓' : 'Agregar'; b.classList.toggle('lamp', !ya); });
  let idB = 0, tB = 0;
  const buscar = async (tipo) => {
    const res = z.querySelector(tipo === 'mod' ? '.tl-res' : '.tl-resp'); if (!res) return; const id = ++idB;
    const q = tipo === 'mod' ? mesa.q : mesa.qp, fac = tipo === 'mod' ? [['project_type:mod'], ['categories:' + mesa.cg], ['versions:' + mesa.mc]] : [['project_type:modpack']];
    res.innerHTML = '<p class="mp-nota">Buscando…</p>';
    let r; try { r = await P.buscar(`/search?query=${encodeURIComponent(q)}&limit=12&index=${q ? 'relevance' : 'downloads'}&facets=${encodeURIComponent(JSON.stringify(fac))}`); }
    catch (err) { if (id === idB) res.innerHTML = '<p class="mp-nota mal">Modrinth no contesta. Revisá la conexión y probá de nuevo en un rato.</p>'; return; }
    if (id !== idB || !el.isConnected) return; const hits = r.hits || [];
    if (!hits.length) { res.innerHTML = `<p class="mp-nota">No encontré nada${tipo === 'mod' ? ` para ${esc(LOADER[mesa.cg])} ${esc(mesa.mc)}` : ''}. Probá otra palabra.</p>`; return; }
    if (tipo === 'mod') hits.forEach(h => P.registrar(h));
    res.innerHTML = hits.map(h => `<div class="mp-mod">${h.icon_url ? `<img src="${esc(h.icon_url)}" alt="" loading="lazy">` : '<i></i>'}<div><b>${esc(h.title)}</b><small>${esc(h.description)}</small>${tipo === 'pack' && (h.versions || []).length ? `<span class="mp-dl">Minecraft ${esc(h.versions[h.versions.length - 1])} · ${Number(h.downloads || 0).toLocaleString('es-AR')} descargas</span>` : ''}</div>
      ${tipo === 'mod' ? `<button type="button" class="btn lamp" data-add="${esc(h.slug)}" data-t="${esc(h.title)}">Agregar</button>` : `<button type="button" class="btn lamp" data-pack="${esc(h.slug)}" data-t="${esc(h.title)}">Instalar</button>`}</div>`).join('');
    res.querySelectorAll('[data-add]').forEach(b => b.onclick = () => { if (!mesa.mods.some(m => m.slug === b.dataset.add)) mesa.mods.push({slug: b.dataset.add, t: b.dataset.t}); elegidos(); marcar(); });
    res.querySelectorAll('[data-pack]').forEach(b => b.onclick = () => versionPack(b));
    marcar();
  };
  // elegir qué versión del pack instalar: por defecto la última estable; se puede cambiar de Minecraft
  const cmpV = (a, b) => b.localeCompare(a, undefined, {numeric: true});
  const versionPack = async b => {
    const caja = b.closest('.mp-mod'); let v = caja.nextElementSibling;
    if (v && v.classList.contains('tl-pver')) { v.remove(); return; }
    v = document.createElement('div'); v.className = 'tl-pver'; v.innerHTML = '<p class="mp-nota">Buscando las versiones del pack…</p>'; caja.after(v);
    let vs; try { vs = await P.buscar('/project/' + encodeURIComponent(b.dataset.pack) + '/version'); } catch (e) { v.innerHTML = '<p class="mp-nota mal">Modrinth no contesta. Probá de nuevo en un rato.</p>'; return; }
    vs = (vs || []).filter(x => (x.files || []).some(f => /\.mrpack$/i.test(f.filename || '')));
    if (!vs.length) { v.innerHTML = '<p class="mp-nota mal">Ese pack no tiene versiones para instalar.</p>'; return; }
    const est = vs.find(x => x.version_type === 'release') || vs[0], mc0 = [...(est.game_versions || [])].sort(cmpV)[0];
    const mcs = [...new Set(vs.flatMap(x => x.game_versions || []))].sort(cmpV), tipo = {beta: ' · beta', alpha: ' · alfa'};
    v.innerHTML = `<div class="mp-fila"><label>Minecraft <select class="tl-pmc" aria-label="Versión de Minecraft del pack">${mcs.map(m => `<option${m === mc0 ? ' selected' : ''}>${esc(m)}</option>`).join('')}</select></label>
      <label>Versión del pack <select class="tl-pv" aria-label="Versión del pack"></select></label><button type="button" class="btn lamp tl-pok">Instalar esta versión</button></div>`;
    const sm = v.querySelector('.tl-pmc'), sv = v.querySelector('.tl-pv');
    const llenar = () => { const l = vs.filter(x => (x.game_versions || []).includes(sm.value)), d = l.find(x => x.version_type === 'release') || l[0];
      sv.innerHTML = l.map(x => `<option value="${esc(x.id)}"${x === d ? ' selected' : ''}>${esc(x.version_number || x.name)}${tipo[x.version_type] || ''}${x === d && x.version_type === 'release' ? ' (la última estable)' : ''}</option>`).join(''); };
    sm.onchange = llenar; llenar();
    v.querySelector('.tl-pok').onclick = () => { B.closePanel(); P.packModrinth(b.dataset.pack, b.dataset.t, sv.value); };
  };
  const viejo = src => { B.openBuild(-1); requestAnimationFrame(() => B.panel?.querySelector(`[data-src="${src}"]`)?.click()); };
  const pedir = async () => {
    try { if (!mesa.vers) { mesa.vers = await P.versiones(); if (!mesa.mc) mesa.mc = mesa.vers.includes('1.21.1') ? '1.21.1' : mesa.vers[0]; } } catch (err) { mesa.vers = null; }
    try { const v = await P.cargadores(mesa.mc); mesa.cargs = (v || []).map(x => x.id || x).filter(x => LOADER[x] && x !== 'vanilla'); } catch (err) { mesa.cargs = []; }
    if (!mesa.cg || (mesa.cg !== 'vanilla' && !mesa.cargs.includes(mesa.cg))) mesa.cg = mesa.cargs.includes('neoforge') ? 'neoforge' : mesa.cargs[0] || 'vanilla';
    if (el.isConnected) pintar();
  };
  const pintar = () => {
    let s = `<div class="mp-fila mp-tabs" role="tablist">${TABS.map(([k, t]) => `<button type="button" role="tab" aria-selected="${mesa.tab === k}" class="btn ${mesa.tab === k ? 'lamp' : ''}" data-mt="${k}">${t}</button>`).join('')}</div>`;
    if (mesa.tab === 'crear') {
      const vs = mesa.vers || [];
      s += `<label class="lbl" for="tl-nom">Nombre</label><input class="in" id="tl-nom" maxlength="40" value="${esc(mesa.nombre || nombreDef())}">
        <label class="lbl" for="tl-mc">Versión de Minecraft</label><select class="in" id="tl-mc">${vs.length ? vs.map(v => `<option ${v === mesa.mc ? 'selected' : ''}>${esc(v)}</option>`).join('') : '<option>Buscando versiones (hace falta internet)…</option>'}</select>
        <label class="lbl">Tipo de mundo</label><div class="row">${['vanilla', ...(mesa.cargs || [])].map(id => `<button type="button" class="btn ${mesa.cg === id ? 'lamp' : ''}" data-cg="${id}">${id === 'vanilla' ? 'Sin mods' : LOADER[id]}</button>`).join('')}${mesa.cargs ? '' : '<span class="mp-nota">Cargando…</span>'}</div>
        ${mesa.cg === 'vanilla' ? '<p class="mp-nota">Es el Minecraft de siempre. Para sumarle mods elegí NeoForge o Fabric; si no sabés cuál, NeoForge.</p>'
          : `<label class="lbl" id="tl-nmods">Mods (${mesa.mods.length})</label><div class="row tl-elegidos"></div>
            <div class="mp-fila"><input id="tl-q" placeholder="Buscar mods en Modrinth (por ejemplo: sodium, create, jei)" aria-label="Buscar mods" value="${esc(mesa.q)}"></div>
            <div class="mp-res tl-res"></div><p class="mp-nota">Las dependencias se suman solas. Después cambiás los mods desde el mismo mundo: "Mods de este mundo" o el botón Mods.</p>`}
        <details class="tl-aspecto"></details>
        <div class="foot tl-pie"><button type="button" class="btn lamp" id="tl-crear" ${mesa.vers ? '' : 'disabled'}>Crear mundo</button></div>`;
    } else if (mesa.tab === 'pack') {
      s += `<div class="mp-fila"><input id="tl-qp" placeholder="Buscar modpacks en Modrinth" aria-label="Buscar modpacks" value="${esc(mesa.qp)}"></div><div class="mp-res tl-resp"></div>
        <p class="mp-nota">¿Es de CurseForge? En la app de CurseForge exportá el perfil (.zip) y traelo desde la pestaña Importar: CurseForge no deja bajar sus packs desde otros launchers.</p>`;
    } else if (mesa.tab === 'importar') {
      s += `<div class="choices"><button type="button" class="choice" id="tl-imp"><div><b>Un archivo de modpack</b><span>.mrpack de Modrinth o el .zip que exporta CurseForge. También podés soltarlo sobre la ventana.</span></div></button>
        <button type="button" class="choice" data-viejo="otro"><div><b>De otro launcher</b><span>CurseForge, Prism, Modrinth App, MultiMC o ATLauncher. Se copia; el original queda como está.</span></div></button>
        <button type="button" class="choice" data-viejo="mundo"><div><b>Un mundo que ya tengas</b><span>La carpeta o el .zip de un mundo de Minecraft.</span></div></button></div>`;
    } else {
      s += `<div class="choices"><button type="button" class="choice" data-viejo="link"><div><b>Tengo un link de mi amigo</b><span>Pegalo y Tellurion baja todo solo, mods incluidos.</span></div></button>
        <button type="button" class="choice" data-viejo="ip"><div><b>Tengo la dirección de un servidor</b><span>Por ejemplo mi.server.com. Para servidores sin mods.</span></div></button></div>`;
    }
    z.innerHTML = s;
    z.querySelectorAll('[data-mt]').forEach(b => b.onclick = () => { if (b.dataset.mt === 'crear') return abrirCreador(); mesa.tab = b.dataset.mt; pintar(); });
    z.querySelectorAll('[data-viejo]').forEach(b => b.onclick = () => viejo(b.dataset.viejo));
    const imp = z.querySelector('#tl-imp'); if (imp) imp.onclick = () => P.importar();
    if (mesa.tab === 'pack') { const q = z.querySelector('#tl-qp'); q.oninput = () => { mesa.qp = q.value.trim(); clearTimeout(tB); tB = setTimeout(() => buscar('pack'), 300); }; buscar('pack'); }
    if (mesa.tab !== 'crear') return;
    aspecto(); elegidos();
    const nom = z.querySelector('#tl-nom'); nom.oninput = () => { mesa.nombre = nom.value; };
    z.querySelector('#tl-mc').onchange = ev => { mesa.mc = ev.target.value; mesa.cargs = null; pintar(); pedir(); };
    z.querySelectorAll('[data-cg]').forEach(b => b.onclick = () => { mesa.cg = b.dataset.cg; pintar(); });
    const q = z.querySelector('#tl-q'); if (q) { q.oninput = () => { mesa.q = q.value.trim(); clearTimeout(tB); tB = setTimeout(() => buscar('mod'), 300); }; if (mesa.cargs) buscar('mod'); }
    z.querySelector('#tl-crear').onclick = async () => {
      const nombre = (z.querySelector('#tl-nom').value || nombreDef()).trim().slice(0, 40) || nombreDef(), mc = mesa.mc, cg = mesa.cg, mods = mesa.mods.map(m => m.slug);
      Object.assign(mesa, {nombre: '', mods: [], q: ''}); B.closePanel();
      if (cg === 'vanilla') return P.mundoVanilla(nombre, mc);
      try { await P.cargar(); } catch (err) {}
      const usados = new Set(P.lista().map(D => D.name)); let n = nombre, k = 2; while (usados.has(n)) n = `${nombre} ${k++}`;
      const D = P.lista()[P.nuevo(n, `${LOADER[cg]} ${mc}`)]; D.mods.push(...mods);
      const c = await P.crearMundo(D, nombre);
      if (c) B.toast(`${nombre} está listo con ${mods.length} ${mods.length === 1 ? 'mod' : 'mods'} (más sus dependencias). Para cambiarlos: botón Mods con el mundo en la mesa.`, 7000);
    };
  };
  pintar(); pedir();
}
window.TEL_MODPACK = async i => { E3()?.banco(false); (await import('./modpacks.js')).abrirModpacks(i); };

// ---------- sonidos del taller: chasquidos sintetizados, sin archivos; el audio se suspende solo y en reposo no gasta ----------
let ac = null, idAc = 0;
function audio() {
  if (guarda('oc-sonido') === '0') return null;
  try { ac = ac || new AudioContext(); if (ac.state === 'suspended') ac.resume(); clearTimeout(idAc); idAc = setTimeout(() => ac.suspend(), 2500); return ac; } catch (e) { return null; }
}
function golpe(a, t, frec, dur, vol) {
  const buf = a.createBuffer(1, Math.ceil(a.sampleRate * dur), a.sampleRate), d = buf.getChannelData(0);
  for (let i = 0; i < d.length; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / d.length) ** 3;
  const n = a.createBufferSource(), f = a.createBiquadFilter(), g = a.createGain(); n.buffer = buf; f.type = 'bandpass'; f.frequency.value = frec; f.Q.value = 5; g.gain.value = vol;
  n.connect(f).connect(g).connect(a.destination); n.start(t);
}
function sonidoEngranajes() { const a = audio(); if (!a) return; const t = a.currentTime + .01; for (let i = 0; i < 7; i++) golpe(a, t + i * .042, 1500 + (i % 2) * 700, .03, .09); }
function tic() { const a = audio(); if (!a) return; const t = a.currentTime + .01; golpe(a, t, 3400, .022, .08); golpe(a, t + .48, 2500, .022, .06); }

// ---------- vos: nombre y skin de la cuenta real ----------
const nick = () => B.jugador || 'Vos';
const skin = () => { const cv = B.skin(); try { return cv ? cv.toDataURL() : 0; } catch (e) { return 0; } };
addEventListener('th-skin', () => E3()?.ponerSkin(skin()));
// visor de la skin en el panel de la cuenta: skinview3d (MIT), girable con el mouse; se libera al cerrar el panel
let visor = null;
const conSkin = cv => { try { return !!cv && cv.getContext('2d').getImageData(8, 8, 8, 8).data.some((v, i) => i % 4 === 3 && v > 0); } catch (e) { return false; } };   // sin skin todavía no se muestra una silueta negra
new MutationObserver(async () => {
  if (visor && !visor.canvas.isConnected) { visor.dispose(); visor = null; }
  const sk = document.querySelector('.panel .skins'); if (!sk || visor || !conSkin(B.skin()) || sk.previousElementSibling?.classList.contains('visor-skin')) return;
  const c = document.createElement('canvas'); c.className = 'visor-skin'; c.setAttribute('aria-hidden', 'true'); sk.before(c);
  try { const {SkinViewer, IdleAnimation} = await import('skinview3d');
    visor = new SkinViewer({canvas: c, width: 150, height: 210, skin: B.skin(), zoom: .8, animation: new IdleAnimation()});
    visor.controls.enableZoom = false; visor.controls.enablePan = false;
  } catch (e) { console.warn('visor de skin', e); c.remove(); }
}).observe(document.body, {childList: true, subtree: true});
addEventListener('th-skin', () => { const cv = B.skin(); if (visor && cv) visor.loadSkin(cv); });
import('./gui-mc.js').then(m => m.cargarGui());
import('./letra-mc.js').then(m => m.cargarLetra());

let pagina = 0;
// ícono del mundo (un ítem del jar, elegido en el creador): la url, o '' mientras se lee del jar (después avisa con tel-icono)
const icoUrl = {};
function iconoMundo(id) {
  const n = guarda('tel-icono-' + id); if (!n) return ''; if (icoUrl[n] != null) return icoUrl[n];
  icoUrl[n] = ''; import('./creador.js').then(m => m.iconoDe(n)).then(u => { if (u) { icoUrl[n] = u; dispatchEvent(new CustomEvent('tel-icono')); } else delete icoUrl[n]; }, () => delete icoUrl[n]);
  return '';
}
window.TH = {mundosVisibles, protagonista, elegir, nuevoMundo: t => nuevoMundo(t), iconoMundo, cambiarProtagonista, panelPlanos: (p, m) => p === 'nuevo' || !m ? nuevoMundo() : apariencia(m), panelCuenta: () => B.openMe(), abrirAjuste,
  nick, skin, txtEstado, colorDeNombre, sonidoEngranajes, tic, get pagina() { return pagina; }, set pagina(v) { pagina = v; }, get panelAbierto() { return B.panelOpen(); }, get sel() { return null; }};

// cambios de las casas (ping, obra, amigos) y del nombre -> repintar el taller
let antes = '';
const firma = () => casas().map(h => [h.casa.id, h.state, h.online, h.dormido, h.calor, h.jug, (h.nombres || []).join(','), h.name, h.paso, h.linea, B.RUN[h.casa.id]?.activo].join('~')).join('|') + nick();
const repintar = () => { if (document.hidden) return; const f = firma(); if (f === antes) return; antes = f; pintarBarra(); E3()?.pintar(); };
addEventListener('th-casas', repintar); addEventListener('tel-icono', () => { antes = ''; repintar(); }); setInterval(repintar, 3000); document.addEventListener('visibilitychange', repintar);

// ---------- objetos: la lista para tocar sin buscar en 3D ----------
const verObj = $('#ver-objetos'), listaObj = $('#lista-objetos');
function mostrarObjetos(on) {
  verObj.classList.toggle('on', on); verObj.setAttribute('aria-expanded', on); listaObj.hidden = !on;
  if (!on || !E3()) return;
  const l = [{panel: 'cuenta', nombre: nick(), que: 'Tu cuenta y tu skin'}, ...E3().objetos, {panel: 'mods', nombre: 'Modpacks', que: 'Crear modpacks y buscar mods en Modrinth'}];
  listaObj.innerHTML = l.map(o => `<button type="button" data-p="${o.panel}"><b>${B.esc(o.nombre)}</b><small>${B.esc(o.que)}</small></button>`).join('');
  listaObj.querySelectorAll('[data-p]').forEach(b => b.onclick = () => { mostrarObjetos(false); abrirAjuste(b.dataset.p); });
}
verObj.onclick = () => mostrarObjetos(listaObj.hidden);
// Mods: un panel claro de modpacks (crear, buscar en Modrinth, activar/desactivar, exportar). Lo viejo (mods guardados, celular) se abre desde ahí
// Mods: el modpack del mundo que está en la mesa (si salió de la mesa del relojero); si no, la lista de modpacks
const abrirModpacks = async () => { mostrarObjetos(false); E3()?.banco(false); const m = protagonista(), i = m ? B.packs.borrador?.(m.h) ?? -1 : -1;
  (await import('./modpacks.js')).abrirModpacks(i >= 0 ? i : null); };
$('#tel-mods').onclick = abrirModpacks;
// barra: Jugar con el elegido (un clic: abre su casa y aprieta Jugar), Nuevo mundo, Configuración
function jugar() { const m = protagonista(); if (!m) return nuevoMundo(); elegir(m); if (m.h.state === 'built') requestAnimationFrame(() => B.panel?.querySelector('#play:not([disabled])')?.click()); }
function pintarBarra() { const m = protagonista(), b = $('#b-jugar'); if (!b) return; b.querySelector('small').textContent = m ? txtEstado(m)[1] + ' · ' + m.nombre : 'Armá uno en «Nuevo mundo»'; }
$('#b-jugar').onclick = jugar; $('#b-nuevo').onclick = () => nuevoMundo();
$('#b-importar').onclick = () => { mostrarObjetos(false); window.TEL_IMPORTAR([]); };
window.TEL_PROTA = () => protagonista();

// ---------- 3D o liviano ----------
// el 3D ya no dibuja nada en reposo: la foto queda solo para cuando no hay WebGL (el viejo ajuste 'oc-liviano' ya no cuenta)
const sinWebGL = () => { try { return !document.createElement('canvas').getContext('webgl2'); } catch (e) { return true; } };
window.TALLER_LIVIANO = sinWebGL();
// el taller de bloques lee el jar del juego; si no hay jar (o falla), va el de respaldo
async function armarTaller() {
  if (window.TALLER_LIVIANO) return import('./liviano.js');
  try { return await import('./escena-mc.js'); } catch (e) { console.warn('taller de bloques no disponible, va el de respaldo:', e); delete window.escena3d; }
  window.TALLER_LIVIANO = true; return import('./liviano.js');   // sin jar de Minecraft todavía: el taller de respaldo, dibujado acá
}
try { await armarTaller(); }
catch (e) { $('#cargando').textContent = 'No se pudo armar el taller: ' + e.message; console.error(e); }
const p = protagonista(); if (p) B.enfocar(p.h.i);
E3()?.ponerSkin(skin()); antes = ''; repintar();
