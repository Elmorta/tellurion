// Modpacks: crear uno en un paso, buscar mods en Modrinth con filtros, agregarlos con un clic, activar/desactivar, revisar dependencias,
// crear la instancia y exportar .mrpack. Modelo: Modrinth App y Prism. Usa los mismos borradores y comandos que la mesa vieja (__bosque.packs).
const B = () => window.__bosque, P = () => B().packs, esc = s => B().esc(String(s ?? ''));
const LOADERS = ['NeoForge', 'Fabric', 'Forge', 'Quilt'], VERSIONES = ['1.21.1', '1.21.4', '1.20.1', '1.19.2', '1.18.2'];
const CATS = [['', 'Todas las categorías'], ['adventure', 'Aventura'], ['decoration', 'Decoración'], ['equipment', 'Equipamiento'], ['food', 'Comida'], ['game-mechanics', 'Mecánicas'],
  ['library', 'Librerías'], ['magic', 'Magia'], ['management', 'Gestión'], ['mobs', 'Criaturas'], ['optimization', 'Rendimiento'], ['storage', 'Almacenamiento'],
  ['technology', 'Tecnología'], ['transportation', 'Transporte'], ['utility', 'Utilidades'], ['worldgen', 'Generación de mundo']];
const ORDEN = [['downloads', 'Más descargados'], ['follows', 'Más seguidos'], ['relevance', 'Más relevantes'], ['updated', 'Recién actualizados'], ['newest', 'Más nuevos']];
const apagados = D => { try { return JSON.parse(localStorage.getItem('tel-off-' + D.name) || '[]'); } catch (e) { return []; } };
const sueltos = D => { try { return JSON.parse(localStorage.getItem('tel-sueltos-' + D.name) || '[]'); } catch (e) { return []; } };
const guardarApagados = (D, l) => { try { localStorage.setItem('tel-off-' + D.name, JSON.stringify(l)); } catch (e) {} };
const miles = n => n >= 1e6 ? (n / 1e6).toFixed(1).replace('.0', '') + ' M' : n >= 1e3 ? Math.round(n / 1e3) + ' mil' : String(n || 0);
const opciones = (l, v) => l.map(x => Array.isArray(x) ? x : [x, x]).map(([k, t]) => `<option value="${esc(k)}"${k === v ? ' selected' : ''}>${esc(t)}</option>`).join('');
let el = null, zona = null, busca = {q: '', cat: '', ord: 'downloads'}, idBusca = 0, tBusca = 0;
const vivo = () => el && el.isConnected;

export async function abrirModpacks(i = null) {
  el = B().openPanel(B().head('Mods', 'El modpack de cada mundo') + '<div class="mp"><p class="mp-nota">Cargando tus modpacks…</p></div>', '', 'house');
  try { await P().cargar(); } catch (e) {}
  if (vivo()) i == null ? lista() : pack(i);
}
const cuerpo = h => { const c = el.querySelector('.mp'); c.innerHTML = h; return c; };

function lista() {
  const L = P().lista();
  const c = cuerpo(`
    <div class="set mp-nuevo"><b>Cada mundo tiene su modpack</b><p class="mp-nota">Se arma al crear el mundo en la mesa del relojero: nombre, versión, loader y mods en un solo paso.</p>
      <div class="mp-fila"><button type="button" class="btn lamp" id="mp-crear">Nuevo mundo con mods</button></div></div>
    <label class="lbl">Tus modpacks</label>
    ${L.length ? L.map((D, i) => `<button type="button" class="choice" data-i="${i}"><div><b>${esc(D.name)}</b><span>${esc(D.ver)} · ${D.mods.length} mods${P().instancia?.(D) ? ' · mundo: ' + esc(P().instancia(D).casa.nombre) : ' · sin mundo todavía'}</span></div></button>`).join('') : '<p class="mp-nota">Todavía no hay ninguno. Tocá "Nuevo mundo con mods".</p>'}
    <div class="mp-fila"><button type="button" class="btn" id="mp-importar">Importar modpack…</button><span class="mp-nota">El .zip que exporta CurseForge o un .mrpack de Modrinth. También podés soltarlo sobre la ventana.</span></div>
    <div class="mp-fila"><button type="button" class="btn" data-viejo="pared">Mods guardados</button><button type="button" class="btn" data-viejo="loro">Mods enviados desde el celular</button></div>`);
  c.querySelector('#mp-crear').onclick = () => window.TH.panelPlanos('nuevo');
  c.querySelectorAll('[data-i]').forEach(b => b.onclick = () => pack(+b.dataset.i));
  c.querySelector('#mp-importar').onclick = () => P().importar();
  c.querySelectorAll('[data-viejo]').forEach(b => b.onclick = () => B().abrirMods(b.dataset.viejo));
}

function pack(i, tab = 'instalados') {
  const D = P().lista()[i]; if (!D) return lista();
  const off = apagados(D), [ld, mc] = D.ver.split(' '), h = P().instancia?.(D);
  const c = cuerpo(`
    <div class="mp-fila mp-top"><button type="button" class="btn" id="mp-volver">← Modpacks</button><b class="mp-tit">${esc(D.name)}</b><span class="mp-ver">${esc(ld)} · Minecraft ${esc(mc)}</span></div>
    <div class="mp-fila">${h ? `<button type="button" class="btn lamp" id="mp-play">Jugar</button><button type="button" class="btn" id="mp-act" title="Baja la última versión compatible de cada mod en ${esc(h.casa.nombre)}, sin rehacerla">Actualizar todo</button>`
      : '<button type="button" class="btn lamp" id="mp-jugar">Crear el mundo y jugar</button>'}<button type="button" class="btn" id="mp-revisar">Revisar compatibilidad</button>
      <button type="button" class="btn" id="mp-exp">Exportar .mrpack</button><button type="button" class="btn" id="mp-borrar">Borrar lista</button></div>
    <div class="mp-aviso" hidden></div>
    <div class="mp-fila mp-tabs" role="tablist"><button type="button" role="tab" class="btn ${tab === 'instalados' ? 'lamp' : ''}" data-t="instalados">Instalados (${D.mods.length + off.length})</button>
      <button type="button" role="tab" class="btn ${tab === 'buscar' ? 'lamp' : ''}" data-t="buscar">Buscar mods</button></div>
    <div class="mp-zona"></div>`);
  zona = c.querySelector('.mp-zona');
  c.querySelector('#mp-volver').onclick = lista;
  c.querySelectorAll('[data-t]').forEach(b => b.onclick = () => pack(i, b.dataset.t));
  const j = c.querySelector('#mp-jugar'); if (j) j.onclick = () => { if (!D.mods.length) return aviso(c, 'Agregá al menos un mod en "Buscar mods".'); P().crear(D); };
  const pl = c.querySelector('#mp-play'); if (pl) pl.onclick = () => { B().openHouse(h); requestAnimationFrame(() => B().panel?.querySelector('#play:not([disabled])')?.click()); };
  const ac = c.querySelector('#mp-act'); if (ac) ac.onclick = () => actualizarTodo(c, D, h, ac);
  c.querySelector('#mp-exp').onclick = () => { if (!D.mods.length) return aviso(c, 'El modpack está vacío: agregá mods antes de exportarlo.'); P().exportar(D); };
  c.querySelector('#mp-revisar').onclick = () => revisar(c, D);
  c.querySelector('#mp-borrar').onclick = ev => {
    if (ev.currentTarget.dataset.seguro) { P().borrar(i); guardarApagados(D, []); return lista(); }
    ev.currentTarget.dataset.seguro = '1'; ev.currentTarget.textContent = h ? '¿Borrar esta lista? El mundo queda. Tocá otra vez' : '¿Borrar? Tocá otra vez';
  };
  tab === 'buscar' ? buscador(D) : instalados(D);
}
async function actualizarTodo(c, D, h, b) {
  if (!D.mods.length) return aviso(c, 'El modpack está vacío: agregá mods antes de actualizar.');
  b.disabled = true; aviso(c, `Buscando la última versión compatible de cada mod y bajándola en <b>${esc(h.casa.nombre)}</b>… Puede tardar unos minutos.`);
  try {
    const r = await P().actualizar(D, h); if (!vivo()) return;
    aviso(c, `Listo: <b>${esc(h.casa.nombre)}</b> quedó al día con ${r.n} ${r.n === 1 ? 'archivo' : 'archivos'}. Antes de cambiar nada guardé una foto de los mods, por si querés volver.` +
      (r.faltan.length ? ` Sin versión para ${esc(D.ver)}: ${r.faltan.slice(0, 5).map(x => esc(x.nombre || x.mod)).join(', ')}.` : ''), r.faltan.length > 0);
  } catch (e) {
    if (vivo()) aviso(c, `No se pudo actualizar: ${esc(e?.message || e)}. Revisá la conexión y tocá <b>Actualizar todo</b> otra vez; lo que ya bajó queda.`, true);
  } finally { if (b.isConnected) b.disabled = false; }
}
function aviso(c, t, mal) { const a = c.querySelector('.mp-aviso'); a.hidden = false; a.classList.toggle('mal', !!mal); a.innerHTML = t; }
async function revisar(c, D) {
  aviso(c, 'Revisando versiones y dependencias en Modrinth…');
  let r; try { r = await P().resolver(D); } catch (e) { return aviso(c, 'Modrinth no contesta. Revisá la conexión y probá de nuevo en un rato.', true); }
  if (!vivo()) return; const f = r.faltan || [], n = (r.archivos || []).length;
  aviso(c, f.length ? `<b>${f.length} sin versión para ${esc(D.ver)}:</b> ${f.slice(0, 6).map(x => esc(x.nombre || x.mod)).join(', ')}. Quitalos o cambiá de versión; el resto (${n} ${n === 1 ? 'archivo' : 'archivos'} con dependencias) anda.`
    : `Todo compatible: ${n} ${n === 1 ? 'archivo' : 'archivos'} contando las dependencias, que se agregan solas.`, f.length > 0);
}

async function instalados(D) {
  const off = apagados(D), todos = [...D.mods, ...off];
  if (!todos.length) { zona.innerHTML = '<p class="mp-nota">Este modpack no tiene mods todavía. Abrí "Buscar mods" y agregá los que quieras.</p>'; return; }
  const falta = todos.filter(s => !P().ficha(s)); if (falta.length) { zona.innerHTML = '<p class="mp-nota">Cargando…</p>'; try { await P().traer(falta); } catch (e) {} if (!vivo()) return; }
  zona.innerHTML = todos.map(s => { const m = P().ficha(s) || {n: s, d: ''}, on = !off.includes(s);
    return `<div class="mp-mod${on ? '' : ' off'}">${m.icono ? `<img src="${esc(m.icono)}" alt="" loading="lazy">` : '<i></i>'}<div><b>${esc(m.n)}</b><small>${esc(m.d)}</small></div>
      <button type="button" class="lever ${on ? 'on' : ''}" data-sw="${esc(s)}" aria-label="${on ? 'Desactivar' : 'Activar'} ${esc(m.n)}" title="${on ? 'Activado' : 'Desactivado'}"></button>
      <button type="button" class="btn" data-q="${esc(s)}">Quitar</button></div>`; }).join('') +
    (sueltos(D).length ? `<p class="mp-nota">Además tiene ${sueltos(D).length} ${sueltos(D).length === 1 ? 'mod que no está' : 'mods que no están'} en Modrinth (${sueltos(D).slice(0, 4).map(esc).join(', ')}${sueltos(D).length > 4 ? '…' : ''}): se quedan como están.</p>` : '') +
    (P().instancia?.(D) ? '<p class="mp-nota">Los cambios de esta lista llegan al mundo cuando tocás <b>Actualizar todo</b>.</p>' : '<p class="mp-nota">Al crear el mundo se baja la última versión compatible de cada mod.</p>');
  zona.querySelectorAll('[data-sw]').forEach(b => b.onclick = () => { const s = b.dataset.sw, l = apagados(D), j = D.mods.indexOf(s);
    if (j >= 0) { D.mods.splice(j, 1); l.push(s); } else { D.mods.push(s); l.splice(l.indexOf(s), 1); } guardarApagados(D, l); instalados(D); contar(D); });
  zona.querySelectorAll('[data-q]').forEach(b => b.onclick = () => { const s = b.dataset.q, j = D.mods.indexOf(s); if (j >= 0) D.mods.splice(j, 1);
    guardarApagados(D, apagados(D).filter(x => x !== s)); instalados(D); contar(D); });
}
const contar = D => { const t = el?.querySelector('[data-t="instalados"]'); if (t) t.textContent = `Instalados (${D.mods.length + apagados(D).length})`; };

function buscador(D) {
  zona.innerHTML = `<div class="mp-fila"><input id="mp-q" placeholder="Buscar mods en Modrinth" aria-label="Buscar mods" value="${esc(busca.q)}">
    <select id="mp-cat" aria-label="Categoría">${opciones(CATS, busca.cat)}</select><select id="mp-ord" aria-label="Ordenar">${opciones(ORDEN, busca.ord)}</select></div>
    <p class="mp-nota">Solo aparecen mods para ${esc(D.ver)}.</p><div class="mp-res"></div>`;
  const q = zona.querySelector('#mp-q'), go = () => { busca = {q: q.value.trim(), cat: zona.querySelector('#mp-cat').value, ord: zona.querySelector('#mp-ord').value}; clearTimeout(tBusca); tBusca = setTimeout(() => buscar(D), 280); };
  q.oninput = go; zona.querySelector('#mp-cat').onchange = go; zona.querySelector('#mp-ord').onchange = go; buscar(D); q.focus();
}
async function buscar(D) {
  const res = zona?.querySelector('.mp-res'); if (!res) return; const id = ++idBusca, [ld, mc] = D.ver.split(' ');
  const fac = [['project_type:mod'], ['categories:' + ld.toLowerCase()], ['versions:' + mc], ...(busca.cat ? [['categories:' + busca.cat]] : [])];
  const ord = busca.q || busca.ord !== 'relevance' ? busca.ord : 'downloads';
  res.innerHTML = '<p class="mp-nota">Buscando…</p>';
  let r; try { r = await P().buscar(`/search?query=${encodeURIComponent(busca.q)}&limit=24&index=${ord}&facets=${encodeURIComponent(JSON.stringify(fac))}`); }
  catch (e) { if (id === idBusca) res.innerHTML = '<p class="mp-nota mal">Modrinth no contesta. Revisá la conexión y probá de nuevo en un rato.</p>'; return; }
  if (id !== idBusca || !vivo()) return; const hits = r.hits || [];
  if (!hits.length) { res.innerHTML = '<p class="mp-nota">No hay resultados con esos filtros. Probá otra palabra o "Todas las categorías".</p>'; return; }
  hits.forEach(h => P().registrar(h));
  const pintar = () => { const off = apagados(D);
    res.innerHTML = hits.map(h => { const ya = D.mods.includes(h.slug) ? 'Agregado ✓' : off.includes(h.slug) ? 'Desactivado' : '';
      return `<div class="mp-mod">${h.icon_url ? `<img src="${esc(h.icon_url)}" alt="" loading="lazy">` : '<i></i>'}<div><b>${esc(h.title)}</b><small>${esc(h.description)}</small>
        <span class="mp-dl">${miles(h.downloads)} descargas · ${esc(h.author)}</span></div>
        <button type="button" class="btn ${ya ? '' : 'lamp'}" data-add="${esc(h.slug)}" ${ya ? 'disabled' : ''}>${ya || 'Agregar'}</button></div>`; }).join('');
    res.querySelectorAll('[data-add]').forEach(b => b.onclick = () => { D.mods.push(b.dataset.add); pintar(); contar(D);
      B().toast(`Agregado. Sus dependencias se suman solas cuando tocás Actualizar todo o creás el mundo.`); }); };
  pintar();
}
