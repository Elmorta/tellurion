// Importar (0.6.0): todo lo que se suelta en la ventana o se elige con el botón "Importar". Mods, resource packs,
// shaders y datapacks sueltos; modpacks (.mrpack, .zip de CurseForge, instancias de otros launchers); mundos; listas
// de mods; y links (Modrinth, CurseForge y los dominios que permite la especificación .mrpack).
// Lo de la propia compu se acepta (con aviso si un .jar no está en Modrinth); lo que se baja, solo de esos dominios.
// Se ve con los componentes de "Pegar lista de mods": lista negra del juego e íconos de Pixelarticons (MIT).
// Referente de UX: la importación de Prism Launcher y de Modrinth App (sin código de ellos: son GPL).
const B = () => window.__bosque, esc = s => B().esc(String(s ?? ''));
const inv = (c, a) => window.__TAURI__.core.invoke(c, a);
const MR = r => inv('modrinth_pedir', {ruta: r, cuerpo: null});
let el = null, filas = [], otros = null, buscando = false;
const vivo = () => el && el.isConnected && B().panel === el;

const QUE = {mod: 'Mod', resourcepack: 'Resource pack', shader: 'Shader', datapack: 'Datapack', mrpack: 'Modpack de Modrinth', curseforge: 'Modpack de CurseForge',
  instancia: 'Modpack de otro launcher', 'instancia-zip': 'Modpack exportado de otro launcher', mundo: 'Mundo', lista: 'Lista de mods', skin: 'Skin', no: 'No reconocido'};
const LOADER = {fabric: 'Fabric', neoforge: 'NeoForge', forge: 'Forge', quilt: 'Quilt', vanilla: 'Vanilla'};
const ADONDE = {mod: 'mods', resourcepack: 'resourcepacks', shader: 'shaderpacks'};
// mundos propios (los de un servidor los arma el dueño)
const mundos = () => B().houses.filter(h => h.casa && ['mundo', 'pack'].includes(h.casa.tipo));
const elegido = () => { const p = window.TEL_PROTA?.(); return p?.h?.casa && ['mundo', 'pack'].includes(p.h.casa.tipo) ? p.h : mundos()[0] || null; };

export async function abrir(rutas = []) {
  if (!vivo()) {
    el = B().openPanel(B().head('Importar', 'mods, packs, mundos y modpacks') + '<div class="im"></div>', '', 'house');
    el.classList.add('importar'); filas = [];
    pintar();
    if (!otros && !buscando) { buscando = true; inv('importar_buscar').then(v => { otros = v || []; }, () => { otros = []; }).finally(() => { buscando = false; if (vivo()) pintar(); }); }
  }
  if (rutas.length) await sumar(rutas);
}

/* ---------------------------------------------------------------------------------------------------- reconocer -- */
async function sumar(rutas) {
  const nuevas = rutas.filter(r => !filas.some(f => f.ruta === r));
  if (!nuevas.length) return;
  const espera = nuevas.map(r => ({ruta: r, nombre: r.split(/[\\/]/).pop(), tipo: '…', estado: 'mirando'}));
  filas.push(...espera); pintar();
  let det = [];
  try { det = await inv('importar_detectar', {rutas: nuevas}); } catch (e) { det = nuevas.map(r => ({ruta: r, tipo: 'no', motivo: String(e)})); }
  for (const d of det) { const f = filas.find(x => x.ruta === d.ruta); if (f) Object.assign(f, d, {estado: d.tipo === 'no' ? 'no' : 'listo', destino: defecto(d)}); }
  pintar();
}
const defecto = d => ['mod', 'resourcepack', 'shader', 'datapack'].includes(d.tipo) ? elegido()?.casa.id || '' : d.tipo === 'mundo' ? 'nuevo' : '';

async function traerLink(txt) {
  const t = txt.trim(); if (!t) return;
  // varias líneas o algo que no es un link: es una lista de mods
  if (!/^https:\/\/\S+$/.test(t)) return pegarLista(t);
  const caja = el.querySelector('#im-link'), b = el.querySelector('#im-ir'); b.disabled = true; b.textContent = 'Buscando…';
  try {
    const r = await inv('importar_link', {url: t});
    if (r.tipo === 'archivo') { await sumar([r.ruta]); caja.value = ''; return; }
    let slug = r.proyecto || r.slug, nota = '';
    let p = await MR(`/project/${encodeURIComponent(slug)}`).catch(() => null);
    if (r.tipo === 'curseforge') {
      if (!p) { B().toast('Eso está en CurseForge, que no deja bajar archivos sin su app, y no encontré el mismo proyecto en Modrinth. Bajalo de la página de CurseForge y soltalo acá.', 9000); return; }
      nota = 'Lo encontré en Modrinth con el mismo nombre que en CurseForge.';
    }
    if (!p) { B().toast('No encontré ese proyecto en Modrinth.', 5000); return; }
    if (p.project_type === 'modpack') { await B().packs.traerModrinth(p.slug, r.version || null, p.title); B().closePanel?.(); return; }
    filas.push({ruta: 'modrinth:' + p.id, nombre: p.title, tipo: ['mod', 'resourcepack', 'shader', 'datapack'].includes(r.clase) ? r.clase : p.project_type === 'plugin' ? 'mod' : p.project_type, estado: 'listo', remoto: {id: p.id, version: r.version || null},
      modrinth: {titulo: p.title, icono: p.icon_url, slug: p.slug}, nota, destino: elegido()?.casa.id || ''});
    caja.value = ''; pintar();
  } catch (e) { B().toast(String(e.message || e), 8000); }
  finally { if (b.isConnected) { b.disabled = false; b.textContent = 'Traer'; } }
}

async function pegarLista(texto) {
  B().closePanel?.();
  (await import('./creador.js')).pegarLista(texto);
}

/* --------------------------------------------------------------------------------------------------------- dibujo -- */
function detalle(f) {
  if (f.estado === 'mirando') return 'Mirando qué es…';
  if (f.estado === 'no') return f.motivo || 'No sé qué hacer con esto.';
  if (f.estado === 'hecho') return f.hecho;
  const m = f.modrinth;
  let s = QUE[f.tipo] || f.tipo;
  if (f.tipo === 'mod' && f.cargador) s += ` de ${LOADER[f.cargador] || f.cargador}`;
  if (f.tipo === 'instancia' && f.inst) s += ` (${f.inst.launcher}) · Minecraft ${f.inst.minecraft || '?'} · ${LOADER[f.inst.cargador] || f.inst.cargador} · ${f.inst.mods} mods`;
  if (['mod', 'resourcepack', 'shader', 'datapack'].includes(f.tipo) && !f.carpeta && !f.remoto)
    s += m ? ` · está en Modrinth (${m.titulo}${m.numero ? ' ' + m.numero : ''}): se va a poder actualizar` : ' · no está en Modrinth: fijate que sea de alguien de confianza antes de jugar';
  if (f.nota) s += ' · ' + f.nota;
  if (f.tipo === 'mod' && f.cargador && f.destino) { const h = B().houses.find(x => x.casa?.id === f.destino);
    const c = String(h?.casa.cargador || '').toLowerCase(); if (c && c !== f.cargador && !(c === 'quilt' && f.cargador === 'fabric') && !(c === 'neoforge' && f.cargador === 'forge' && h.casa.minecraft === '1.20.1')) s += ` · ojo: ese mundo es ${LOADER[c] || c}, puede no andar`; }
  if (f.tipo === 'mundo') s += ' · se copia: el original queda como estaba';
  if (f.tipo === 'instancia' || f.tipo === 'instancia-zip') s += ' · se copia: el original queda como estaba';
  return s;
}
function selMundo(f, k) {
  const L = mundos(), nuevo = f.tipo === 'mundo';
  if (!L.length && !nuevo) return '<span class="mp-nota">Primero creá un mundo.</span>';
  return `<select data-dest="${k}" aria-label="A qué mundo va ${esc(f.nombre)}">${nuevo ? `<option value="nuevo"${f.destino === 'nuevo' ? ' selected' : ''}>Mundo nuevo</option>` : ''}${L.map(h => `<option value="${esc(h.casa.id)}"${h.casa.id === f.destino ? ' selected' : ''}>${nuevo ? 'Sumarlo a ' : ''}${esc(h.name)}</option>`).join('')}</select>`
    + (f.tipo === 'datapack' && f.partidas ? `<select data-part="${k}" aria-label="En qué partida">${f.partidas.length ? f.partidas.map(p => `<option value="${esc(p.carpeta)}"${p.carpeta === f.partida ? ' selected' : ''}>${esc(p.nombre)}</option>`).join('') : '<option value="">Ese mundo no tiene partidas todavía</option>'}</select>` : '');
}
const BOTON = {mod: 'Agregar', resourcepack: 'Agregar', shader: 'Agregar', datapack: 'Agregar', mrpack: 'Crear mundo', curseforge: 'Crear mundo', instancia: 'Traer', 'instancia-zip': 'Traer', mundo: 'Traer', lista: 'Abrir la lista', skin: 'Usar de skin'};
function fila(f, k) {
  const ic = f.estado === 'hecho' ? 'check' : f.estado === 'no' ? 'close' : (f.tipo === 'mod' && !f.modrinth && !f.remoto) ? 'warning-diamond' : '';
  const ctl = f.estado === 'listo' ? `<div class="im-ctl">${['mod', 'resourcepack', 'shader', 'datapack', 'mundo'].includes(f.tipo) ? selMundo(f, k) : ''}
      ${f.tipo === 'instancia' || f.tipo === 'instancia-zip' ? `<label class="ar-si"><input type="checkbox" data-mundos="${k}" ${f.conMundos !== false ? 'checked' : ''}> con sus partidas</label>` : ''}
      <button type="button" class="btn lamp" data-ir="${k}">${BOTON[f.tipo] || 'Importar'}</button></div>` : f.estado === 'yendo' ? '<span class="mp-nota">Copiando…</span>' : '';
  return `<div class="cr-pr ${f.estado === 'no' ? 'mal' : f.estado === 'hecho' ? 'ok' : ic ? 'duda' : ''}" role="listitem">${ic ? `<i class="cr-ic ic-${ic}" aria-hidden="true"></i>` : `<i class="im-ico">${f.modrinth?.icono ? `<img src="${esc(f.modrinth.icono)}" alt="">` : ''}</i>`}
    <div><span class="cr-q">${esc(f.nombre)}</span><small>${esc(detalle(f))}</small></div>${ctl}</div>`;
}
function filaOtro(x, k) {
  return `<div class="cr-pr" role="listitem"><i class="im-ico">${x.icono ? `<img src="${esc(x.icono)}" alt="">` : ''}</i><div><span class="cr-q">${esc(x.nombre || 'Sin nombre')}</span>
    <small>${esc(x.launcher)} · Minecraft ${esc(x.minecraft || '?')} · ${esc(LOADER[x.cargador] || x.cargador)} · ${x.mods} mods${x.mundos ? ` · ${x.mundos} ${x.mundos === 1 ? 'partida' : 'partidas'}` : ''}${x.yaEsta ? ' · ya la trajiste' : ''}</small></div>
    <div class="im-ctl">${x.mundos ? `<label class="ar-si"><input type="checkbox" data-omundos="${k}" checked> con sus partidas</label>` : ''}<button type="button" class="btn ${x.yaEsta ? '' : 'lamp'}" data-otro="${k}">${x.yaEsta ? 'Traer otra vez' : 'Traer'}</button></div></div>`;
}

function pintar() {
  if (!vivo()) return; const z = el.querySelector('.im'), foco = document.activeElement?.id;
  const porL = {}; for (const [k, x] of (otros || []).entries()) (porL[x.launcher] ||= []).push([k, x]);
  z.innerHTML = `<p class="mp-nota">Soltá archivos o carpetas en cualquier parte de la ventana, o elegilos acá. Sirven mods (.jar), resource packs, shaders y datapacks (.zip), modpacks (.mrpack o el .zip de CurseForge), instancias de otros launchers, mundos y listas de mods (.txt).</p>
    <div class="mp-fila"><button type="button" class="btn" id="im-arch">Elegir archivos…</button><button type="button" class="btn" id="im-carp">Elegir una carpeta…</button></div>
    <label class="lbl" for="im-link">Un link o una lista de mods</label>
    <div class="mp-fila im-linkf"><textarea id="im-link" class="in" rows="1" spellcheck="false" placeholder="https://modrinth.com/mod/sodium  ·  CurseForge, GitHub, GitLab…  ·  o una lista, uno por renglón"></textarea><button type="button" class="btn" id="im-ir">Traer</button></div>
    ${filas.length ? `<span class="lbl">Para importar</span><div class="cr-pres im-lista" role="list" aria-label="Para importar">${filas.map(fila).join('')}</div>` : ''}
    <span class="lbl">De otros launchers de esta compu</span>
    ${otros === null ? '<p class="mp-nota">Buscando Prism, MultiMC, CurseForge, Modrinth App, ATLauncher, GDLauncher y el launcher oficial…</p>'
      : !otros.length ? '<p class="mp-nota">No encontré instancias de otros launchers. Si tenés una en otra carpeta, elegila con «Elegir una carpeta…».</p>'
      : `<div class="cr-pres im-lista" role="list" aria-label="Instancias de otros launchers">${Object.entries(porL).map(([l, L]) => `<div class="im-grupo lbl">${esc(l)}</div>${L.map(([k, x]) => filaOtro(x, k)).join('')}`).join('')}</div>
         <p class="mp-nota">Solo las leo: se copian a un mundo nuevo y el original queda como estaba.</p>`}`;
  conectar();
  if (foco && z.querySelector('#' + foco)) z.querySelector('#' + foco).focus();
}

function conectar() {
  const z = el.querySelector('.im');
  z.querySelector('#im-arch').onclick = async () => { const r = await inv('elegir', {titulo: 'Elegí qué importar', filtro: 'Mods, packs, modpacks y mundos (*.jar;*.zip;*.mrpack;*.txt)|*.jar;*.zip;*.mrpack;*.txt', carpeta: false}).catch(() => null); if (r) sumar([r]); };
  z.querySelector('#im-carp').onclick = async () => { const r = await inv('elegir', {titulo: 'Elegí la carpeta (una instancia, un mundo o un pack)', filtro: null, carpeta: true}).catch(() => null); if (r) sumar([r]); };
  const ta = z.querySelector('#im-link');
  ta.oninput = () => { ta.rows = Math.min(8, Math.max(1, ta.value.split('\n').length)); };
  ta.onkeydown = e => { if (e.key === 'Enter' && (e.ctrlKey || !ta.value.includes('\n'))) { e.preventDefault(); traerLink(ta.value); } };
  z.querySelector('#im-ir').onclick = () => traerLink(ta.value);
  z.querySelectorAll('[data-dest]').forEach(s => s.onchange = () => { const f = filas[+s.dataset.dest]; f.destino = s.value; f.partidas = null; if (f.tipo === 'datapack') partidas(f); pintar(); });
  z.querySelectorAll('[data-part]').forEach(s => s.onchange = () => { filas[+s.dataset.part].partida = s.value; });
  z.querySelectorAll('[data-mundos]').forEach(c => c.onchange = () => { filas[+c.dataset.mundos].conMundos = c.checked; });
  z.querySelectorAll('[data-ir]').forEach(b => b.onclick = () => importar(+b.dataset.ir));
  z.querySelectorAll('[data-otro]').forEach(b => b.onclick = () => { const k = +b.dataset.otro, c = z.querySelector(`[data-omundos="${k}"]`); traerInstancia(otros[k], c ? c.checked : false); });
  for (const f of filas) if (f.tipo === 'datapack' && f.estado === 'listo' && f.destino && !f.partidas) partidas(f);
}
async function partidas(f) {
  f.partidas = [];
  try { f.partidas = ((await inv('casa_mundos', {id: f.destino})).mundos || []).map(m => ({carpeta: m.carpeta || m.id || m.nombre, nombre: m.nombre || m.carpeta})); } catch (e) {}
  f.partida = f.partidas[0]?.carpeta || ''; if (vivo()) pintar();
}

/* ------------------------------------------------------------------------------------------------------ importar -- */
async function importar(k) {
  const f = filas[k]; if (!f || f.estado !== 'listo') return;
  const listo = txt => { f.estado = 'hecho'; f.hecho = txt; pintar(); };
  try {
    switch (f.tipo) {
      case 'mod': case 'resourcepack': case 'shader': case 'datapack': {
        if (!f.destino) return B().toast('Elegí a qué mundo va.', 4000);
        const h = B().houses.find(x => x.casa?.id === f.destino);
        f.estado = 'yendo'; pintar();
        let ruta = f.ruta;
        if (f.remoto) ruta = await bajarDeModrinth(f, h);
        if (ruta === true) return listo(`Agregado a ${h.name}.`);
        const n = await inv('importar_suelto', {id: f.destino, ruta, tipo: f.tipo, mundo: f.partida || null});
        if (h?.th) { h.th.mods = null; h.th.hist = null; }
        return listo(`Agregado a ${h?.name || 'el mundo'} como ${n}.`);
      }
      case 'mrpack': case 'curseforge': B().closePanel?.(); return B().packs.traerArchivo([f.ruta]);
      case 'mundo': {
        if (f.destino === 'nuevo') { B().closePanel?.(); return B().packs.traerArchivo([f.ruta]); }
        f.estado = 'yendo'; pintar();
        await inv('mundo_traer', {ruta: f.ruta, id: f.destino});
        return listo(`Copiado a ${B().houses.find(x => x.casa?.id === f.destino)?.name || 'el mundo'}.`);
      }
      case 'instancia': return traerInstancia(f.inst, f.conMundos !== false);
      case 'instancia-zip': { f.estado = 'yendo'; pintar(); const inst = await inv('importar_instancia_zip', {ruta: f.ruta}); return traerInstancia(inst, f.conMundos !== false); }
      case 'lista': return pegarLista(f.texto || '');
      case 'skin': B().closePanel?.(); return B().packs.traerArchivo([f.ruta]);
    }
  } catch (e) { f.estado = 'listo'; pintar(); B().toast(String(e.message || e), 8000); }
}
function traerInstancia(inst, conMundos) { B().closePanel?.(); return B().packs.traerInstancia(inst, conMundos, true); }

// un proyecto de Modrinth (de un link): la versión que va con el mundo; si no hay, la más nueva, marcada como no probada
async function bajarDeModrinth(f, h) {
  const c = h.casa, cg = String(c.cargador || '').toLowerCase(), lds = cg === 'quilt' ? ['quilt', 'fabric'] : [cg];
  let vs = [];
  if (f.remoto.version) vs = [await MR(`/version/${encodeURIComponent(f.remoto.version)}`).catch(() => null) || await MR(`/project/${f.remoto.id}/version/${encodeURIComponent(f.remoto.version)}`).catch(() => null)].filter(Boolean);
  if (!vs.length) vs = await MR(`/project/${f.remoto.id}/version?game_versions=${encodeURIComponent(JSON.stringify([c.minecraft]))}${f.tipo === 'mod' ? `&loaders=${encodeURIComponent(JSON.stringify(lds))}` : f.tipo === 'datapack' ? `&loaders=${encodeURIComponent('["datapack"]')}` : ''}`).catch(() => []) || [];
  let noProbada = false;
  if (!vs.length) {   // no dice que ande con este Minecraft: primero una del mismo loader, si no, la más nueva
    const todas = await MR(`/project/${f.remoto.id}/version`).catch(() => []) || []; noProbada = true;
    vs = f.tipo === 'mod' ? todas.filter(v => v.loaders?.some(l => lds.includes(l))) : todas; if (!vs.length) vs = todas;
  }
  const v = vs.find(x => x.version_type === 'release') || vs[0];
  if (!v) throw new Error(`${f.nombre} no tiene archivos para bajar.`);
  const a = v.files.find(x => x.primary) || v.files[0];
  if (noProbada) B().toast(`${f.nombre} no dice que ande con ${LOADER[cg] || cg} ${c.minecraft}: agrego la ${v.version_number} igual (no probada).`, 8000);
  if (f.tipo === 'datapack') return (await inv('importar_link', {url: a.url})).ruta;   // a la partida, como un suelto
  await inv('casa_bajar', {id: c.id, adonde: ADONDE[f.tipo], url: a.url, archivo: a.filename, sha1: a.hashes.sha1});
  if (h.th) { h.th.mods = null; h.th.hist = null; }
  return true;
}
