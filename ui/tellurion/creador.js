// Creador de modpacks: "Nuevo mundo" abre esto. Paso 1 (lo básico) y paso 2 (contenido de Modrinth), con "Tu modpack" al costado.
// Experiencia de uso tomada como referencia de Modrinth App (crear instancia y agregar contenido) y del diálogo "Agregar mods" de
// Prism Launcher; no hay código de ellos (son GPL). Lo visual sale del jar de Minecraft (botones, pestañas, slider, barra de
// experiencia, íconos de ítems), Pixelarticons (MIT) y la letra del juego.
// Red: todo pasa por modrinth_pedir (Rust: User-Agent genérico y respeta el rate-limit); los archivos se bajan de cdn.modrinth.com
// verificando el sha1 (pack_casa), con reintentos.
const B = () => window.__bosque, P = () => B().packs, TH = () => window.TH, esc = s => B().esc(String(s ?? ''));
const inv = (c, a) => window.__TAURI__.core.invoke(c, a), oir = (e, f) => window.__TAURI__.event.listen(e, f);
const enc = x => encodeURIComponent(typeof x === 'string' ? x : JSON.stringify(x));
const MR = ruta => P().buscar(ruta);

const LOADER = {vanilla: 'Sin mods', neoforge: 'NeoForge', fabric: 'Fabric', quilt: 'Quilt'};
const AYUDA = {vanilla: 'El Minecraft de siempre, sin agregados. No lleva contenido extra.',
  neoforge: 'La mayoría de los mods grandes (Create, Mekanism, Farmer\'s Delight). Si no sabés cuál elegir, este.',
  fabric: 'Mods livianos y rápidos; Sodium e Iris nacieron acá.', quilt: 'Parecido a Fabric y usa casi todos sus mods.'};
const TIPOS = [['mod', 'Mods'], ['resourcepack', 'Resource packs'], ['shader', 'Shaders'], ['datapack', 'Datapacks']];
const NOTA = {mod: 'Cambian o suman cosas al juego.', resourcepack: 'Cambian cómo se ven los bloques y los ítems; no tocan el juego.',
  shader: 'Luces, sombras y agua. Se suma Iris (u Oculus) solo. Piden una placa de video que ande bien.',
  datapack: 'Solo aparecen los que vienen también como mod: así andan en todos los mundos que crees.'};
const CATS = {
  mod: [['', 'Todas las categorías'], ['adventure', 'Aventura'], ['decoration', 'Decoración'], ['equipment', 'Equipamiento'], ['food', 'Comida'], ['game-mechanics', 'Mecánicas'],
    ['library', 'Librerías'], ['magic', 'Magia'], ['management', 'Gestión'], ['mobs', 'Criaturas'], ['optimization', 'Rendimiento'], ['storage', 'Almacenamiento'],
    ['technology', 'Tecnología'], ['transportation', 'Transporte'], ['utility', 'Utilidades'], ['worldgen', 'Generación de mundo']],
  resourcepack: [['', 'Todas las categorías'], ['vanilla-like', 'Parecido al original'], ['realistic', 'Realista'], ['simplistic', 'Simple'], ['themed', 'Temático'],
    ['tweaks', 'Retoques'], ['utility', 'Útiles'], ['combat', 'Combate'], ['decoration', 'Decoración'], ['modded', 'Para mods']],
  shader: [['', 'Todas las categorías'], ['vanilla-like', 'Parecido al original'], ['semi-realistic', 'Semirrealista'], ['realistic', 'Realista'], ['fantasy', 'Fantasía'],
    ['cartoon', 'Caricatura'], ['potato', 'Para compus lentas'], ['low', 'Livianos'], ['medium', 'Medianos'], ['high', 'Pesados']]};
CATS.datapack = CATS.mod;
const ORDEN = [['downloads', 'Más descargados'], ['updated', 'Recién actualizados'], ['relevance', 'Más parecidos a lo que buscás']];
// atajos para novatos: listas de mods populares de Modrinth (de decenas a cientos de millones de descargas cada uno, dic. 2026).
// Cada fila es una lista de alternativas: va la primera que tenga versión para el loader y el Minecraft elegidos.
const ATAJOS = [
  {k: 'rendimiento', t: 'Rendimiento', d: 'Más FPS y menos memoria: Sodium (o Embeddium), Lithium, FerriteCore, Entity Culling, ImmediatelyFast y ModernFix.',
    mods: [['sodium', 'embeddium'], ['lithium'], ['ferrite-core'], ['entityculling'], ['immediatelyfast'], ['modernfix']]},
  {k: 'shaders', t: 'Shaders', d: 'Luces y sombras: Iris (u Oculus) con el shader Complementary Reimagined.', mods: [['iris', 'oculus']], shader: 'complementary-reimagined'},
  {k: 'vida', t: 'Calidad de vida', d: 'JEI (recetas), Jade (qué estás mirando), AppleSkin (comida), Mouse Tweaks, Xaero\'s Minimap y Controlling (buscar teclas).',
    mods: [['jei'], ['jade'], ['appleskin'], ['mouse-tweaks'], ['xaeros-minimap'], ['controlling']]}];
// íconos del mundo: ítems del propio jar de Minecraft (no vienen en Tellurion)
const ITEMS = ['diamond_pickaxe', 'iron_sword', 'bow', 'fishing_rod', 'compass_00', 'clock_00', 'map', 'book', 'spyglass', 'lantern',
  'apple', 'golden_apple', 'cake', 'emerald', 'diamond', 'redstone', 'ender_pearl', 'ender_eye', 'nether_star', 'totem_of_undying'];
const RUTA_ITEM = n => `assets/minecraft/textures/item/${n}.png`;
const ALTO = 78;   // alto fijo de cada fila de resultados: la lista se dibuja por partes (virtualizada)

let el = null, z = null;
const st = {paso: 1, nombre: '', icono: 'diamond_pickaxe', mc: '', cg: 'neoforge', vers: null, cargs: null, ram: 0, ramMax: 16, java: '',
  tab: 'mod', q: '', cat: '', ord: 'downloads', items: new Map(), avisos: [], ocupado: 0, creando: null};
const res = {hits: [], total: 0, id: 0, cargando: false, error: '', foco: -1};
const cacheV = new Map(), cacheP = new Map(), iconos = {};
const vivo = () => el && el.isConnected;
const tipos = () => st.cg === 'quilt' ? ['quilt', 'fabric'] : [st.cg];
const nombreDef = () => ('Mundo de ' + (B().jugador || 'Vos')).slice(0, 40);
const miles = n => n >= 1e6 ? (n / 1e6).toFixed(1).replace('.0', '') + ' M' : n >= 1e3 ? Math.round(n / 1e3) + ' mil' : String(n || 0);
const mb = b => (b / 1048576).toFixed(b < 10485760 ? 1 : 0).replace('.', ',') + ' MB';
const hace = f => { const d = Math.round((Date.now() - Date.parse(f)) / 864e5); return !(d >= 0) ? '' : d < 1 ? 'hoy' : d === 1 ? 'ayer' : d < 60 ? `hace ${d} días` : d < 730 ? `hace ${Math.round(d / 30)} meses` : `hace ${Math.round(d / 365)} años`; };
const opciones = (l, v) => l.map(([k, t]) => `<option value="${esc(k)}"${k === v ? ' selected' : ''}>${esc(t)}</option>`).join('');
const anunciar = t => { const a = el?.querySelector('.cr-vivo'); if (a) a.textContent = t; };
const leerIconos = async () => { if (iconos._ok) return; try { const v = await inv('mc_leer', {rutas: ITEMS.map(RUTA_ITEM)}); ITEMS.forEach((n, i) => { if (v[i]) iconos[n] = v[i]; }); iconos._ok = v.some(Boolean); } catch (e) {} };
export const iconoDe = async n => { if (!n) return ''; if (!iconos._ok) await leerIconos(); return iconos[n] || ''; };

export async function abrirCreador() {
  el = B().openPanel(B().head('Nuevo mundo', 'Armá tu modpack en dos pasos') + '<div class="cr" role="region" aria-label="Creador de mundos"></div><p class="cr-vivo" aria-live="polite"></p>', 'creador', 'house');
  z = el.querySelector('.cr');
  if (st.creando && (st.creando.listo || st.creando.error)) st.creando = null;   // lo terminado no se vuelve a mostrar
  if (!st.nombre) st.nombre = nombreDef();
  pintar(); leerIconos().then(() => vivo() && st.paso === 1 && pintar());
  try { const k = await inv('compu'); st.ramMax = Math.max(4, Math.floor((k.ramGB || 8) - 2)); } catch (e) {}
  pedirVersiones();
}

async function pedirVersiones() {
  try { if (!st.vers) { st.vers = await P().versiones(); if (!st.mc) st.mc = st.vers.includes('1.21.1') ? '1.21.1' : st.vers[0]; } } catch (e) { st.vers = null; }
  try { st.cargs = (await P().cargadores(st.mc) || []).filter(x => LOADER[x.id] && x.id !== 'vanilla'); } catch (e) { st.cargs = []; }
  if (st.cg !== 'vanilla' && !st.cargs.some(x => x.id === st.cg)) st.cg = st.cargs[0]?.id || 'vanilla';
  if (vivo()) pintar();
}

/* ------------------------------------------------------------------------------------------------------------- dibujo -- */
function pintar() {
  if (!vivo()) return;
  const enMain = z.querySelector('.cr-main'), foco = document.activeElement?.id;
  z.innerHTML = `<div class="cr-main">
      <div class="cr-tabs cr-pasos" role="tablist" aria-label="Pasos">
        <button type="button" role="tab" id="cr-p1" class="cr-tab" aria-selected="${st.paso === 1}" tabindex="${st.paso === 1 ? 0 : -1}">1. Lo básico</button>
        <button type="button" role="tab" id="cr-p2" class="cr-tab" aria-selected="${st.paso === 2}" tabindex="${st.paso === 2 ? 0 : -1}" ${st.cg === 'vanilla' ? 'aria-disabled="true" title="Sin mods no lleva contenido extra"' : ''}>2. Contenido</button>
      </div>
      <div class="cr-cuerpo">${st.paso === 1 ? paso1() : paso2()}</div>
    </div>
    <aside class="cr-lado" aria-label="Tu modpack">${lado()}</aside>`;
  conectar();
  if (foco && z.querySelector('#' + foco)) z.querySelector('#' + foco).focus(); else if (!enMain) z.querySelector('#cr-nom')?.focus();
}

function paso1() {
  const vs = verLista(), c = (st.cargs || []).find(x => x.id === st.cg);
  const ico = ITEMS.map((n, i) => `<button type="button" role="radio" class="cr-slot" data-ico="${n}" aria-checked="${st.icono === n}" tabindex="${st.icono === n ? 0 : -1}" aria-label="${n.replace(/_0+$/, '').replace(/_/g, ' ')}">${iconos[n] ? `<img src="${iconos[n]}" alt="">` : ''}</button>`).join('');
  const lds = ['vanilla', ...(st.cargs || []).map(x => x.id)];
  return `<div class="cr-paso1">
    <label class="lbl" for="cr-nom">Nombre del mundo</label><input class="in" id="cr-nom" maxlength="40" value="${esc(st.nombre)}" autocomplete="off">
    <span class="lbl" id="cr-ico-l">Ícono</span>
    ${iconos._ok ? `<div class="cr-iconos" role="radiogroup" aria-labelledby="cr-ico-l">${ico}</div>` : '<p class="mp-nota">Los íconos salen del Minecraft que Tellurion baja solo: aparecen cuando termine.</p>'}
    <label class="lbl" for="cr-mc">Versión de Minecraft</label>
    <div class="mp-fila cr-mcf"><select class="in" id="cr-mc">${vs.length ? vs.map(v => `<option${v === st.mc ? ' selected' : ''}>${esc(v)}</option>`).join('') : '<option>Buscando versiones (hace falta internet)…</option>'}</select>
      <select id="cr-mcfiltro" aria-label="Qué versiones mostrar">${[['estables', 'Estables'], ['snapshots', 'Con snapshots'], ['todas', 'Todas, también las viejas']].map(([k, t]) => `<option value="${k}"${(st.verFiltro || 'estables') === k ? ' selected' : ''}>${t}</option>`).join('')}</select></div>
    ${st.verFiltro && st.verFiltro !== 'estables' ? '<p class="mp-nota">Las snapshots son versiones de prueba de Mojang y las muy viejas pueden no abrir: casi ningún mod anda con ellas.</p>' : ''}
    <span class="lbl" id="cr-cg-l">Tipo de mundo</span>
    <div class="row cr-cgs" role="radiogroup" aria-labelledby="cr-cg-l">${st.cargs ? lds.map(id => `<button type="button" role="radio" class="btn ${st.cg === id ? 'lamp' : ''}" data-cg="${id}" aria-checked="${st.cg === id}" tabindex="${st.cg === id ? 0 : -1}">${LOADER[id]}</button>`).join('') : '<span class="mp-nota">Buscando qué hay para esta versión…</span>'}</div>
    <p class="mp-nota">${esc(AYUDA[st.cg])}${c ? ` Versión de ${esc(LOADER[st.cg])}: <b>${esc(c.version)}</b>, la recomendada (se elige sola).` : ''}</p>
    <details class="cr-avanzado"${st.ram || st.java ? ' open' : ''}><summary class="lbl">Opciones avanzadas: memoria y Java</summary>
      <label class="lbl" for="cr-ram">Memoria para el juego: <b id="cr-ramv">${st.ram ? st.ram + ' GB' : 'automática'}</b></label>
      <div class="mp-fila"><input type="range" class="cr-slider" id="cr-ram" min="0" max="${st.ramMax}" step="1" value="${st.ram}" aria-valuetext="${st.ram ? st.ram + ' GB' : 'automática'}"><button type="button" class="btn" id="cr-ram0">Automática</button></div>
      <p class="mp-nota">Automática es lo mejor casi siempre. Subila solo si el juego se traba con muchos mods; nunca uses toda la de la compu.</p>
      <span class="lbl">Java</span>
      <div class="mp-fila"><span class="cr-java">${st.java ? esc(st.java) : 'Automático: Tellurion usa el que pide esta versión y lo baja si falta.'}</span>
        <button type="button" class="btn" id="cr-java">Elegir java.exe…</button>${st.java ? '<button type="button" class="btn" id="cr-java0">Automático</button>' : ''}</div>
    </details>
    <p class="mp-nota">¿Ya tenés uno armado? <button type="button" class="lnkb" data-otro="pack">Pack listo de Modrinth</button> <button type="button" class="lnkb" data-otro="importar">Importar un archivo</button> <button type="button" class="lnkb" data-otro="server">Servidor de un amigo</button></p>
    <div class="foot cr-pie">${st.cg === 'vanilla' ? '<span class="mp-nota">Listo: tocá Crear mundo, al costado.</span>' : '<button type="button" class="btn lamp" id="cr-sig">Siguiente: elegir mods y más</button>'}</div>
  </div>`;
}

// las versiones según el filtro (las snapshots y las viejas se piden una sola vez)
function verLista() {
  const f = st.verFiltro || 'estables';
  if (f === 'estables' || !st.versTodas) return st.vers || [];
  return st.versTodas.filter(v => v.tipo === 'release' || v.tipo === 'snapshot' || f === 'todas').map(v => v.id);
}

function paso2() {
  if (st.pega) return pegaHtml();
  return `<div class="cr-tabs cr-tipos" role="tablist" aria-label="Qué buscar">${TIPOS.map(([k, t]) => `<button type="button" role="tab" class="cr-tab" data-tipo="${k}" aria-selected="${st.tab === k}" tabindex="${st.tab === k ? 0 : -1}">${t}</button>`).join('')}</div>
    <div class="cr-atajos"><span class="lbl">Packs listos:</span>${ATAJOS.map(a => `<button type="button" class="btn" data-atajo="${a.k}" title="${esc(a.d)}" aria-label="Pack listo ${a.t}: ${esc(a.d)}">${a.t}</button>`).join('')}
      <p class="mp-nota">Mods muy usados para empezar (más FPS, luces y sombras, recetas y minimapa). Después sacás lo que no quieras.</p></div>
    <div class="mp-fila cr-filtros"><input class="cr-buscar" id="cr-q" type="search" placeholder="Buscar ${TIPOS.find(x => x[0] === st.tab)[1].toLowerCase()} en Modrinth" aria-label="Buscar" value="${esc(st.q)}" autocomplete="off">
      <select id="cr-cat" aria-label="Categoría">${opciones(CATS[st.tab], st.cat)}</select><select id="cr-ord" aria-label="Ordenar">${opciones(ORDEN, st.ord)}</select></div>
    <p class="mp-nota">${esc(NOTA[st.tab])} ${st.todo ? `Aparece todo: lo que no dice que ande con <b>${esc(LOADER[st.cg])} ${esc(st.mc)}</b> se puede agregar igual, como no probado.` : `Solo aparece lo que anda con <b>${esc(LOADER[st.cg])} ${esc(st.mc)}</b>.`}
      <label class="ar-si cr-todo"><input type="checkbox" id="cr-todo"${st.todo ? ' checked' : ''}> Mostrar también lo que no dice que ande</label></p>
    <div class="cr-lista" role="list" aria-label="Resultados" tabindex="-1"><div class="cr-alto"></div></div>`;
}

function lado() {
  const L = [...st.items.values()], tam = L.reduce((s, i) => s + (versionDe(i)?.files?.find(f => f.primary)?.size || versionDe(i)?.files?.[0]?.size || 0), 0);
  const grupos = TIPOS.map(([k, t]) => [t, L.filter(i => i.tipo === k)]).filter(g => g[1].length);
  const peleas = conflictos(), C = st.creando, icono = iconos[st.icono];
  const fila = i => { const auto = !i.propio, por = [...i.por].map(p => st.items.get(p)?.t).filter(Boolean);
    return `<li class="cr-item${auto ? ' auto' : ''}">${i.icono ? `<img src="${esc(i.icono)}" alt="" loading="lazy">` : '<i></i>'}<div><b>${esc(i.t)}</b>
      ${auto ? `<small>Se sumó solo: lo necesita ${esc(por.slice(0, 2).join(' y ') || 'otro')}</small>` : ''}
      <select class="cr-ver" data-ver="${esc(i.id)}" aria-label="Versión de ${esc(i.t)}">${i.vs.slice(0, i.todas ? 120 : 30).map(v => `<option value="${esc(v.id)}"${v.id === i.v ? ' selected' : ''}>${esc(v.version_number)}${v.version_type === 'release' ? '' : v.version_type === 'beta' ? ' (beta)' : ' (alfa)'}${v.noProbada ? (v.loaders && !v.loaders.some(l => tipos().includes(l)) && i.tipo === 'mod' ? ` (para ${v.loaders.map(l => LOADER[l] || l).join('/')}, no probada)` : ' (no probada)') : ''}</option>`).join('')}${i.todas ? '' : '<option value="__todas">Ver todas las versiones…</option>'}</select>
      ${versionDe(i)?.noProbada ? '<small class="cr-np">No dice que ande con esta versión: no probada.</small>' : ''}</div>
      <button type="button" class="btn cr-quitar" data-quitar="${esc(i.id)}" ${auto ? `title="Lo necesita ${esc(por[0] || 'otro')}: si lo sacás, ese puede no abrir"` : ''} aria-label="Quitar ${esc(i.t)}">Quitar</button></li>`; };
  let s = `<div class="cr-tit">${icono ? `<img src="${icono}" alt="">` : ''}<div><b>${esc(C?.nombre || st.nombre || nombreDef())}</b><small>${esc(LOADER[C?.cg || st.cg])} · Minecraft ${esc(C?.mc || st.mc || '…')}</small></div></div>`;
  if (C) return s + progreso(C);   // mientras se crea (y al terminar) el costado es la barra y lo que sigue
  s += `<div class="cr-h3f"><h3 class="cr-h3">Tu modpack</h3><button type="button" class="btn" id="cr-pegar" ${st.cg === 'vanilla' ? 'disabled title="Sin mods no lleva contenido extra"' : 'title="Pegá una lista de nombres o links y los agrego solos"'}>Pegar lista de mods</button></div>`;
  // los problemas arriba de todo, que se vean sin bajar
  for (const [a, b] of peleas) s += `<p class="mp-aviso mal"><b>${esc(a.t)}</b> y <b>${esc(b.t)}</b> no andan juntos, según Modrinth. Podés quitar uno, o crear igual y probar.</p>`;
  for (const a of st.avisos) s += `<p class="mp-aviso${a.mal ? ' mal' : ''}">${a.html}</p>`;
  if (st.cg === 'vanilla') s += '<p class="mp-nota">Sin mods: el juego como viene.</p>';
  else if (!L.length) s += '<p class="mp-nota">Todavía vacío. En el paso 2 tocá <b>Agregar</b> en lo que quieras, o probá un pack listo. También podés crearlo vacío y sumar mods después.</p>';
  else s += grupos.map(([t, l]) => `<div class="cr-grupo"><span class="lbl">${t} (${l.length})</span><ul>${l.map(fila).join('')}</ul></div>`).join('');
  if (st.ocupado) s += '<p class="mp-nota">Revisando versiones y dependencias…</p>';
  if (L.length) s += `<p class="cr-total">Total: <b>${mb(tam)}</b> · ${L.length} ${L.length === 1 ? 'archivo' : 'archivos'}</p>`;
  s += `<div class="cr-acciones"><button type="button" class="btn lamp" id="cr-crear" ${!st.vers || st.ocupado ? 'disabled' : ''}>${peleas.length ? 'Crear igual' : 'Crear mundo'}</button>
    ${peleas.length ? '<p class="mp-nota">Con conflictos puede no abrir; si pasa, el arreglador te ayuda.</p>' : ''}
    <div class="mp-fila"><button type="button" class="btn" id="cr-exp" title="Guarda la lista en un archivo para compartirla o abrirla en otro launcher" ${st.cg === 'vanilla' || !L.length ? 'disabled' : ''}>Exportar .mrpack</button><button type="button" class="btn" id="cr-imp" title="Crea un mundo con un modpack que ya tengas en un archivo">Importar .mrpack</button></div></div>`;
  return s;
}

function progreso(C) {
  const p = C.total ? Math.min(1, C.n / C.total) : null;
  return `<div class="cr-prog"><b>${esc(C.fase)}</b>
    <div class="cr-barra${p == null ? ' sin' : ''}" role="progressbar" aria-label="${esc(C.fase)}" aria-valuemin="0" aria-valuemax="100" ${p == null ? '' : `aria-valuenow="${Math.round(p * 100)}"`}><i style="width:${p == null ? 100 : p * 100}%;background-size:${p ? 100 / p : 100}% 100%"></i></div>
    <small>${esc(C.detalle || '')}</small>
    ${C.error ? `<p class="mp-aviso mal" role="alert">${esc(C.error)}</p><div class="mp-fila">${C.nombreFalta ? '<button type="button" class="btn lamp" id="cr-nombre">Elegir mi nombre</button>' : C.c ? '<button type="button" class="btn lamp" id="cr-ver">Abrir el mundo</button>' : '<button type="button" class="btn lamp" id="cr-otra">Probar de nuevo</button><button type="button" class="btn" id="cr-volver">Volver al modpack</button>'}</div>` : ''}
    ${C.listo ? `<div class="mp-fila"><button type="button" class="btn lamp" id="cr-jugar">Jugar</button><button type="button" class="btn" data-close>Cerrar</button></div>` : ''}</div>`;
}

// solo se redibuja el costado (no se pierde lo que estás escribiendo ni dónde está la lista)
function pintarLado() { const a = z?.querySelector('.cr-lado'); if (!a) return; const f = document.activeElement, id = f?.dataset?.ver || f?.dataset?.quitar || f?.id;
  a.innerHTML = lado(); conectarLado(); if (id) a.querySelector(`[data-ver="${CSS.escape(id)}"],#${CSS.escape(id)}`)?.focus(); }

/* -------------------------------------------------------------------------------------------------------- conexiones -- */
// flechas entre botones de un grupo (pestañas, íconos, tipo de mundo): como un grupo de radio/pestañas de verdad
function flechas(caja, sel, elegir) {
  caja?.addEventListener('keydown', e => {
    const l = [...caja.querySelectorAll(sel)], i = l.indexOf(document.activeElement); if (i < 0) return;
    const d = {ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1}[e.key] ?? (e.key === 'Home' ? -i : e.key === 'End' ? l.length - 1 - i : 0); if (!d) return;
    e.preventDefault(); e.stopPropagation(); const j = (i + d + l.length) % l.length; l[j].focus(); elegir?.(l[j]);
  });
}
function conectar() {
  el.querySelectorAll('[data-close]').forEach(b => b.onclick = () => B().closePanel());
  const p1 = z.querySelector('#cr-p1'), p2 = z.querySelector('#cr-p2');
  p1.onclick = () => { st.paso = 1; pintar(); p1.focus(); };
  p2.onclick = () => { if (st.cg === 'vanilla') { const t = 'Sin mods no lleva contenido extra. Para sumar mods, shaders o texturas elegí NeoForge, Fabric o Quilt.'; anunciar(t); return B().toast(t, 5000); } st.paso = 2; pintar(); z.querySelector('#cr-p2').focus(); buscar(true); };
  flechas(z.querySelector('.cr-pasos'), '[role=tab]', b => b.click());
  conectarLado();
  if (st.paso === 1) {
    const nom = z.querySelector('#cr-nom'); nom.oninput = () => { st.nombre = nom.value; const b = z.querySelector('.cr-tit b'); if (b) b.textContent = nom.value || nombreDef(); };
    z.querySelectorAll('[data-ico]').forEach(b => b.onclick = () => { st.icono = b.dataset.ico; pintar(); z.querySelector(`[data-ico="${st.icono}"]`)?.focus(); });
    flechas(z.querySelector('.cr-iconos'), '[data-ico]', b => b.click());
    z.querySelector('#cr-mcfiltro').onchange = async ev => { st.verFiltro = ev.target.value;
      if (st.verFiltro !== 'estables' && !st.versTodas) { try { st.versTodas = await inv('versiones_todas'); } catch (e) { B().toast('No pude traer la lista completa de versiones.', 5000); } }
      if (vivo()) pintar(); };
    z.querySelector('#cr-mc').onchange = ev => { st.mc = ev.target.value; st.cargs = null; limpiarSiCambia(); pintar(); pedirVersiones(); };
    z.querySelectorAll('[data-cg]').forEach(b => b.onclick = () => { if (st.cg === b.dataset.cg) return; st.cg = b.dataset.cg; limpiarSiCambia(); pintar(); z.querySelector(`[data-cg="${st.cg}"]`)?.focus(); });
    flechas(z.querySelector('.cr-cgs'), '[data-cg]', b => b.click());
    const r = z.querySelector('#cr-ram'), rv = z.querySelector('#cr-ramv');
    r.oninput = () => { st.ram = +r.value; const t = st.ram ? st.ram + ' GB' : 'automática'; rv.textContent = t; r.setAttribute('aria-valuetext', t); };
    z.querySelector('#cr-ram0').onclick = () => { st.ram = 0; r.value = 0; r.oninput(); };
    z.querySelector('#cr-java').onclick = async () => { const j = await inv('elegir', {titulo: 'Elegí java.exe', filtro: 'Java (java.exe;javaw.exe)|java.exe;javaw.exe', carpeta: false}).catch(() => null); if (j) { st.java = String(j); pintar(); } };
    const j0 = z.querySelector('#cr-java0'); if (j0) j0.onclick = () => { st.java = ''; pintar(); };
    z.querySelectorAll('[data-otro]').forEach(b => b.onclick = () => b.dataset.otro === 'importar' ? (B().closePanel?.(), window.TEL_IMPORTAR([])) : TH().nuevoMundo(b.dataset.otro));
    const sig = z.querySelector('#cr-sig'); if (sig) sig.onclick = () => p2.click();
    return;
  }
  if (st.pega) return conectarPega();
  z.querySelectorAll('[data-tipo]').forEach(b => b.onclick = () => { if (st.tab === b.dataset.tipo) return; st.tab = b.dataset.tipo; st.cat = ''; pintar(); z.querySelector(`[data-tipo="${st.tab}"]`)?.focus(); buscar(true); });
  flechas(z.querySelector('.cr-tipos'), '[role=tab]', b => b.click());
  z.querySelectorAll('[data-atajo]').forEach(b => b.onclick = () => atajo(ATAJOS.find(a => a.k === b.dataset.atajo), b));
  const q = z.querySelector('#cr-q'); let t = 0;
  const ir = () => { clearTimeout(t); t = setTimeout(() => buscar(true), 320); };   // debounce: espera a que dejes de escribir
  q.oninput = () => { st.q = q.value.trim(); if (st.q && st.ord === 'downloads' && !q.dataset.tocado) { /* con texto se ordena por parecido */ st.ord = 'relevance'; z.querySelector('#cr-ord').value = 'relevance'; } ir(); };
  q.onkeydown = e => { if (e.key === 'ArrowDown') { e.preventDefault(); e.stopPropagation(); enfocarFila(0); } };
  z.querySelector('#cr-cat').onchange = e => { st.cat = e.target.value; buscar(true); };
  z.querySelector('#cr-todo').onchange = e => { st.todo = e.target.checked; pintar(); buscar(true); };
  z.querySelector('#cr-ord').onchange = e => { st.ord = e.target.value; q.dataset.tocado = '1'; buscar(true); };
  const caja = z.querySelector('.cr-lista');
  caja.onscroll = () => requestAnimationFrame(filas);
  caja.addEventListener('keydown', e => {
    const i = res.foco; if (i < 0) return;
    const d = {ArrowDown: 1, ArrowUp: -1, PageDown: 5, PageUp: -5}[e.key] ?? (e.key === 'Home' ? -i : e.key === 'End' ? res.hits.length - 1 - i : 0); if (!d) return;
    e.preventDefault(); e.stopPropagation(); if (i + d < 0) return q.focus(); enfocarFila(Math.min(res.hits.length - 1, i + d));
  });
  caja.addEventListener('focusin', e => { const f = e.target.closest('[data-i]'); if (f) res.foco = +f.dataset.i; });
  filas();
}
function conectarLado() {
  const a = z.querySelector('.cr-lado');
  a.querySelectorAll('[data-close]').forEach(b => b.onclick = () => B().closePanel());
  a.querySelectorAll('[data-quitar]').forEach(b => b.onclick = () => { const i = st.items.get(b.dataset.quitar); quitar(b.dataset.quitar); anunciar(`Quité ${i?.t || ''}.`); });
  a.querySelectorAll('[data-ver]').forEach(s => s.onchange = () => s.value === '__todas' ? todasLasVersiones(s.dataset.ver) : cambiarVersion(s.dataset.ver, s.value));
  a.querySelectorAll('[data-forzar]').forEach(b => b.onclick = () => forzar(b.dataset.forzar));
  const c = a.querySelector('#cr-crear'); if (c) c.onclick = crear;
  const pg = a.querySelector('#cr-pegar'); if (pg) pg.onclick = abrirPega;
  const x = a.querySelector('#cr-exp'); if (x) x.onclick = exportar;
  const m = a.querySelector('#cr-imp'); if (m) m.onclick = () => P().importar();
  const o = a.querySelector('#cr-otra'); if (o) o.onclick = crear;
  const v = a.querySelector('#cr-volver'); if (v) v.onclick = () => { st.creando = null; pintarLado(); };
  const j = a.querySelector('#cr-jugar'); if (j) j.onclick = jugar;
  const n = a.querySelector('#cr-nombre'); if (n) n.onclick = () => { st.creando = null; TH().panelCuenta(); };
  const w = a.querySelector('#cr-ver'); if (w) w.onclick = () => { const c = st.creando?.c; st.creando = null; abrirMundo(c, false); };
}
// cambiar de loader o de Minecraft deja afuera lo elegido (sus versiones eran para el otro): se vuelve a buscar con un clic
function limpiarSiCambia() {
  if (st.pega) { st.pega.run++; st.pega.filas = null; st.pega.corriendo = false; }
  const L = [...st.items.values()].filter(i => i.propio); if (!L.length) { st.items.clear(); return; }
  st.items.clear(); st.avisos = [{html: `Cambiaste la versión o el tipo de mundo: saqué lo que habías elegido (${L.length}) porque era para el otro. Volvé a agregarlo en el paso 2.`}];
}

/* --------------------------------------------------------------------------------------------- búsqueda (Modrinth) -- */
function facetas() {
  const f = [['project_type:' + st.tab]];
  if (!st.todo) f.push(['versions:' + st.mc]);   // "mostrar también lo que no dice que ande": sin filtro de versión ni de loader
  if ((st.tab === 'mod' || st.tab === 'datapack') && !st.todo) f.push(tipos().map(l => 'categories:' + l));
  if (st.tab === 'shader') f.push(['categories:iris']);
  if (st.cat) f.push(['categories:' + st.cat]);
  return f;
}
async function buscar(nueva) {
  if (!vivo() || st.paso !== 2) return;
  if (nueva) { res.hits = []; res.total = 0; res.error = ''; res.foco = -1; const c = z.querySelector('.cr-lista'); if (c) c.scrollTop = 0; }
  const id = nueva ? ++res.id : res.id; res.cargando = true; filas();
  const ord = st.ord === 'relevance' && !st.q ? 'downloads' : st.ord;
  let r;
  try { r = await MR(`/search?query=${enc(st.q)}&limit=40&offset=${res.hits.length}&index=${ord}&facets=${enc(facetas())}`); }
  catch (e) { if (id === res.id) { res.cargando = false; res.error = 'Modrinth no contesta. Revisá la conexión y probá de nuevo en un rato.'; filas(); } return; }
  if (id !== res.id || !vivo()) return;
  res.cargando = false; res.total = r.total_hits || 0; res.hits.push(...(r.hits || [])); filas();
}
function filas() {
  const caja = z?.querySelector('.cr-lista'); if (!caja) return; const alto = caja.querySelector('.cr-alto'), n = res.hits.length;
  if (!n) { alto.style.height = ''; alto.innerHTML = `<p class="mp-nota">${res.error ? `<span class="mal">${esc(res.error)}</span>` : res.cargando ? 'Buscando en Modrinth…' : `No encontré nada para ${esc(LOADER[st.cg])} ${esc(st.mc)}. Probá otra palabra o "Todas las categorías".`}</p>`; return; }
  alto.style.height = (n * ALTO + (res.hits.length < res.total ? ALTO : 0)) + 'px';
  const a = Math.max(0, Math.floor(caja.scrollTop / ALTO) - 4), b = Math.min(n, Math.ceil((caja.scrollTop + caja.clientHeight) / ALTO) + 4);
  const enfocado = document.activeElement?.closest?.('[data-i]')?.dataset.i;
  alto.innerHTML = res.hits.slice(a, b).map((h, k) => fila(h, a + k)).join('') + (n < res.total ? `<p class="mp-nota cr-mas" style="top:${n * ALTO}px">${res.cargando ? 'Trayendo más…' : res.error ? esc(res.error) : ''}</p>` : '');
  alto.querySelectorAll('[data-add]').forEach(btn => btn.onclick = () => alternar(res.hits[+btn.dataset.add], btn));
  if (enfocado != null) alto.querySelector(`[data-i="${enfocado}"] button`)?.focus({preventScroll: true});
  if (b >= n - 8 && n < res.total && !res.cargando && !res.error) buscar(false);   // más resultados al llegar al final
}
function fila(h, i) {
  const ya = st.items.has(h.project_id), auto = ya && !st.items.get(h.project_id).propio;
  return `<div class="cr-fila${ya ? ' ya' : ''}" role="listitem" data-i="${i}" style="top:${i * ALTO}px">${h.icon_url ? `<img src="${esc(h.icon_url)}" alt="" loading="lazy">` : '<i></i>'}
    <div><b>${esc(h.title)}</b> <span class="cr-autor">de ${esc(h.author)}</span><small>${esc(h.description)}</small>
      <span class="mp-dl">${miles(h.downloads)} descargas · actualizado ${hace(h.date_modified)}${ya ? ' · <b>en tu modpack</b>' : ''}</span></div>
    <button type="button" class="btn ${ya ? '' : 'lamp'}" data-add="${i}" ${auto ? 'title="Se sumó solo porque otro lo necesita: si lo sacás, ese puede no abrir"' : ''} aria-label="${ya ? 'Quitar' : 'Agregar'} ${esc(h.title)}">${ya ? (auto ? 'Incluido' : 'Quitar') : 'Agregar'}</button></div>`;
}
function enfocarFila(i) {
  const caja = z.querySelector('.cr-lista'); if (!res.hits.length) return; res.foco = i;
  if (i * ALTO < caja.scrollTop) caja.scrollTop = i * ALTO; else if ((i + 1) * ALTO > caja.scrollTop + caja.clientHeight) caja.scrollTop = (i + 1) * ALTO - caja.clientHeight;
  filas(); caja.querySelector(`[data-i="${i}"] button`)?.focus({preventScroll: true});
}

/* ------------------------------------------------------------------------- el modpack: versiones y dependencias -- */
const versionDe = i => i.vs.find(v => v.id === i.v);
const loadersDe = tipo => tipo === 'resourcepack' ? ['minecraft'] : tipo === 'shader' ? ['iris'] : tipos();
async function versiones(id, tipo) {
  const k = `${id}|${tipo}|${st.cg}|${st.mc}`; if (cacheV.has(k)) return cacheV.get(k);
  let vs = await MR(`/project/${enc(id)}/version?loaders=${enc(loadersDe(tipo))}&game_versions=${enc([st.mc])}`) || [];
  if (tipo === 'datapack') vs = vs.filter(v => /\.jar$/i.test((v.files.find(f => f.primary) || v.files[0])?.filename || ''));   // solo los que vienen como mod
  cacheV.set(k, vs); return vs;
}
async function proyecto(id) {
  if (cacheP.has(id)) return cacheP.get(id);
  const p = await MR(`/project/${enc(id)}`); if (p) { cacheP.set(p.id, p); cacheP.set(p.slug, p); } return p;
}
const ocupado = async f => { st.ocupado++; pintarLado(); try { return await f(); } finally { st.ocupado--; pintarLado(); if (st.paso === 2) filas(); } };

// agrega un proyecto (un hit de la búsqueda o la ficha de /project) y lo que necesita; por = el id de quien lo pide
async function agregar(p, tipo, por = null, callado = false) {
  const id = p.project_id || p.id, ya = st.items.get(id);
  if (por && st.fuera?.has(id)) return false;   // la sacó a mano: no vuelve sola
  if (!por) st.fuera?.delete(id);
  if (ya) { if (por) ya.por.add(por); else ya.propio = true; return true; }
  const vs = await versiones(id, tipo);
  const ya2 = st.items.get(id); if (ya2) { if (por) ya2.por.add(por); else ya2.propio = true; return true; }
  if (!vs.length) { if (!por && !callado) { (st.forzables ||= {})[id] = {p, tipo}; st.avisos.push({mal: true, html: `<b>${esc(p.title)}</b> no dice que ande con ${esc(LOADER[st.cg])} ${esc(st.mc)}. <button type="button" class="btn" data-forzar="${esc(id)}">Agregar igual (no probado)</button>`}); } return false; }
  const v = vs.find(x => x.version_type === 'release') || vs[0];
  const it = {id, slug: p.slug, t: p.title, icono: p.icon_url, cs: p.client_side, tipo, vs, v: v.id, por: new Set(por ? [por] : []), propio: !por};
  st.items.set(id, it); await dependencias(it); return true;
}
async function dependencias(it) {
  const v = versionDe(it); if (!v) return;
  for (const d of v.dependencies || []) {
    if (d.dependency_type !== 'required' || !d.project_id || d.project_id === it.id) continue;
    try { const p = await proyecto(d.project_id); if (p) await agregar(p, 'mod', it.id); } catch (e) {}
  }
  // los shaders necesitan Iris (u Oculus, en loaders viejos)
  if (it.tipo === 'shader' && ![...st.items.values()].some(i => ['iris', 'oculus'].includes(i.slug))) await primeraQueAnde(['iris', 'oculus'], it.id);
}
async function primeraQueAnde(slugs, por = null) {
  for (const s of slugs) { try { const p = await proyecto(s); if (p && (await versiones(p.id, 'mod')).length) { await agregar(p, 'mod', por); return p; } } catch (e) {} }
  return null;
}
function quitar(id) {
  const it = st.items.get(id); if (!it) return;
  if (it.por.size && it.propio) it.propio = false;
  else if (it.por.size) {   // una dependencia: se saca igual (más libre), con aviso, y no se vuelve a sumar sola
    const quien = [...it.por].map(p => st.items.get(p)?.t).filter(Boolean);
    st.items.delete(id); (st.fuera ||= new Set()).add(id);
    st.avisos.push({html: `Sacaste <b>${esc(it.t)}</b>, que lo necesita ${esc(quien.slice(0, 2).join(' y ') || 'otro mod')}: ese puede no abrir. Si te arrepentís, buscalo y agregalo de nuevo.`});
  } else st.items.delete(id);
  podar(); pintarLado(); if (st.paso === 2) filas();
}
// lo que se sumó solo y ya nadie pide, se va
function podar() {
  let cambio = true;
  while (cambio) { cambio = false;
    for (const [id, i] of st.items) { for (const p of [...i.por]) if (!st.items.has(p) || !pide(st.items.get(p), i)) i.por.delete(p);
      if (!i.propio && !i.por.size) { st.items.delete(id); cambio = true; } } }
}
const pide = (a, b) => (versionDe(a)?.dependencies || []).some(d => d.dependency_type === 'required' && d.project_id === b.id) || (a.tipo === 'shader' && ['iris', 'oculus'].includes(b.slug));
async function cambiarVersion(id, vid) {
  const it = st.items.get(id); if (!it) return; it.v = vid;
  await ocupado(async () => { await dependencias(it); podar(); });
}
// todas las versiones de un mod (también betas, alfas y las que no dicen que anden con este Minecraft o loader)
async function todasLasVersiones(id) {
  const it = st.items.get(id); if (!it) return;
  await ocupado(async () => {
    const todas = await MR(`/project/${enc(id)}/version`) || [], ya = new Set(it.vs.map(v => v.id));
    it.vs = [...it.vs, ...todas.filter(v => !ya.has(v.id)).map(v => ({...v, noProbada: true}))]; it.todas = true;
  });
  z?.querySelector(`[data-ver="${CSS.escape(id)}"]`)?.focus();
}
async function forzar(id) {
  const f = st.forzables?.[id]; if (!f) return;
  st.avisos = st.avisos.filter(a => !a.html.includes(`data-forzar="${id}"`));
  await ocupado(async () => {
    const todas = (await MR(`/project/${enc(id)}/version`) || []).map(v => ({...v, noProbada: true}));
    if (!todas.length) { st.avisos.push({mal: true, html: `<b>${esc(f.p.title)}</b> no tiene archivos para bajar.`}); return; }
    const lds = loadersDe(f.tipo), v = todas.find(x => x.loaders?.some(l => lds.includes(l))) || todas[0];
    st.items.set(id, {id, slug: f.p.slug, t: f.p.title, icono: f.p.icon_url, cs: f.p.client_side, tipo: f.tipo, vs: todas, todas: true, v: v.id, por: new Set(), propio: true});
    st.fuera?.delete(id);
  });
}
function conflictos() {
  const L = [...st.items.values()], out = [];
  for (const a of L) for (const d of versionDe(a)?.dependencies || []) if (d.dependency_type === 'incompatible' && st.items.has(d.project_id) && !out.some(([x, y]) => x === st.items.get(d.project_id) && y === a)) out.push([a, st.items.get(d.project_id)]);
  return out;
}
async function alternar(h, btn) {
  if (!h) return;
  if (st.items.has(h.project_id)) { quitar(h.project_id); anunciar(`Quité ${h.title}.`); return; }
  btn.disabled = true; btn.textContent = 'Agregando…'; st.avisos = st.avisos.filter(a => !a.mal);
  const antes = st.items.size;
  const ok = await ocupado(() => agregar(h, st.tab));
  const n = st.items.size - antes - 1;
  anunciar(ok ? `Agregué ${h.title}${n > 0 ? ` y ${n} ${n === 1 ? 'cosa que necesita' : 'cosas que necesita'}` : ''}.` : `${h.title} no tiene versión para ${LOADER[st.cg]} ${st.mc}.`);
}
async function atajo(a, btn) {
  btn.disabled = true; st.avisos = st.avisos.filter(x => !x.mal); const faltan = [];
  await ocupado(async () => {
    for (const alt of a.mods) if (!await primeraQueAnde(alt)) faltan.push(alt.join(' / '));
    if (a.shader) { try { const p = await proyecto(a.shader); if (!p || !await agregar(p, 'shader')) faltan.push(a.shader); } catch (e) { faltan.push(a.shader); } }
  });
  if (vivo()) { btn.disabled = false; if (faltan.length) { st.avisos.push({html: `Del pack <b>${esc(a.t)}</b> no hay versión para ${esc(LOADER[st.cg])} ${esc(st.mc)} de: ${esc(faltan.join(', '))}. El resto quedó agregado.`}); pintarLado(); } }
  anunciar(`Pack ${a.t} agregado${faltan.length ? `, salvo ${faltan.length}` : ''}.`);
}

/* ---------------------------------------------------------------------------------------------- crear y exportar -- */
// lo que va a pack_resolver: mods (con sus versiones fijas) y texturas/shaders aparte, a su carpeta
function pedido() {
  const L = [...st.items.values()], mods = L.filter(i => i.tipo === 'mod' || i.tipo === 'datapack');
  return {sin: [...(st.fuera || [])], mods: mods.map(i => i.id), fijas: Object.fromEntries(mods.map(i => [i.id, i.v])),
    otros: L.filter(i => i.tipo === 'resourcepack' || i.tipo === 'shader').map(i => ({slug: i.slug, proyecto: i.id, nombre: i.t, version: i.v, carpeta: i.tipo === 'shader' ? 'shaderpacks' : 'resourcepacks'}))};
}
async function resolver(paso) {
  const q = pedido(), un = await oir('resolviendo', e => { const p = e.payload || {}; paso?.(p.n, p.total, p.mod); });
  try { return await inv('pack_resolver', {mods: q.mods, cargador: st.cg, minecraft: st.mc, otros: q.otros, fijas: q.fijas, sin: q.sin}); } finally { un(); }
}
async function exportar() {
  const b = z.querySelector('#cr-exp'); b.disabled = true; b.textContent = 'Armando…';
  try { const r = await resolver(); const ruta = await inv('pack_exportar', {nombre: (st.nombre || nombreDef()).trim(), cargador: st.cg, minecraft: st.mc, archivos: r.archivos || [], textos: P().textosPara(r.archivos || [], st.cg, st.mc)});
    B().toast(`Guardé el modpack en ${ruta}. Se abre en Tellurion, Modrinth App o Prism.`, 7000); }
  catch (e) { B().toast('No pude exportarlo: ' + (e?.message || e), 7000); }
  finally { if (b.isConnected) { b.disabled = false; b.textContent = 'Exportar .mrpack'; } }
}
async function crear() {
  const nombre = (st.nombre || nombreDef()).trim().slice(0, 40) || nombreDef(), C = st.creando = {fase: 'Revisando versiones y dependencias', n: 0, total: 0, detalle: '', nombre, cg: st.cg, mc: st.mc};
  const upd = () => { if (st.creando === C) pintarLado(); };
  pintarLado(); let c = null, unB = null, unM = null;
  try {
    if (st.cg === 'vanilla') { C.fase = 'Armando el mundo'; upd(); c = await P().vanillaQuieto(nombre, st.mc); }
    else {
      const r = await resolver((n, total, mod) => { Object.assign(C, {n, total, detalle: mod ? `Mirando ${mod}` : ''}); upd(); });
      if ((r.peleas || []).length) st.avisos.push({html: `Lo creé igual, aunque ${esc(r.peleas[0][0])} y ${esc(r.peleas[0][1])} no andan juntos según Modrinth. Si no abre, tocá Arreglar.`});
      if ((r.faltan || []).length) st.avisos.push({html: `Quedan afuera (no hay versión para ${esc(LOADER[st.cg])} ${esc(st.mc)}): ${esc(r.faltan.slice(0, 4).map(f => f.nombre || f.mod).join(', '))}.`});
      const arch = r.archivos || [];
      Object.assign(C, {fase: 'Bajando y verificando cada archivo', n: 0, total: arch.length, detalle: `${arch.length} archivos, ${mb((r.mb || 0) * 1048576)} en total`}); upd();
      unB = await oir('bajando', e => { const p = e.payload || {}; Object.assign(C, {n: p.n, total: p.total, detalle: `${p.archivo} (se revisa que llegue entero; si se corta, reintenta solo)`}); upd(); });
      c = await P().crearConArchivos(nombre, st.cg, st.mc, arch, P().textosPara(arch, st.cg, st.mc));
    }
    if (!c) throw new Error('No se pudo armar el mundo (el motivo apareció abajo). Revisá la conexión y probá de nuevo: lo que ya bajó no se vuelve a bajar.');
  } catch (e) { unB?.(); C.error = String(e?.message || e); C.fase = 'No se pudo crear'; upd(); return; }
  unB?.();
  // lo que se elige en el paso 1 y no va en el pack: ícono, memoria, Java; y el borrador para editar los mods después (botón Mods)
  try { localStorage.setItem('tel-icono-' + c.id, st.icono); } catch (e) {}
  if (st.ram || st.java) inv('casa_ajustes', {id: c.id, cambios: {...(st.ram ? {ramGB: st.ram} : {}), ...(st.java ? {javaExe: st.java} : {})}}).catch(() => {});
  if (st.cg !== 'vanilla') try { await P().cargar(); const ver = `${LOADER[st.cg]} ${st.mc}`, D = P().lista()[P().nuevo(c.nombre, ver)], q = pedido();
    D.mods.push(...[...st.items.values()].filter(i => i.propio && (i.tipo === 'mod' || i.tipo === 'datapack')).map(i => i.slug)); D.fijas = {[ver]: q.fijas};
    localStorage.setItem('tel-inst-' + D.name, c.id); } catch (e) {}
  dispatchEvent(new CustomEvent('tel-icono'));
  // la instalación del loader y de Java (el motor): se sigue por sus eventos
  Object.assign(C, {fase: `Instalando ${st.cg === 'vanilla' ? 'Minecraft' : LOADER[st.cg]} y Java`, n: 0, total: 0, detalle: 'La primera vez tarda unos minutos.'}); upd();
  const R = () => B().RUN?.[c.id];
  const fin = ok => { unM?.(); if (st.creando !== C) return; C.c = c;
    if (ok) Object.assign(C, {fase: '¡Listo! Tu mundo está armado', n: 1, total: 1, detalle: `${c.nombre} ya está en la mesa.`, listo: c});
    else { const m = [...(R()?.log || [])].reverse().find(x => x.t === 'falla' || x.t === 'error')?.m || '', sinNombre = /elegí tu nombre/i.test(m);
      Object.assign(C, {fase: 'No terminó de instalarse', detalle: '', nombreFalta: sinNombre, error: sinNombre ? 'Falta tu nombre en el juego. Elegilo y después tocá Jugar en el mundo: lo que ya bajó queda.'
        : (m ? m + ' ' : '') + 'Abrí el mundo para ver qué pasó; muchas veces alcanza con tocar Jugar otra vez.'}); }
    upd(); };
  unM = await oir('motor', e => { const {casa, dato: d} = e.payload || {}; if (casa !== c.id || !d) return;
    if (d.t === 'titulo') { C.detalle = d.m; C.n = 0; C.total = 0; upd(); }
    else if (d.t === 'progreso') { Object.assign(C, d.bytesTotal > 0 ? {n: d.bytes, total: d.bytesTotal} : {n: d.n || 0, total: d.total || 0}); upd(); }
    else if (d.t === 'salio') fin((R()?.codigo ?? d.codigo) === 0); });
  if (R() && !R().activo) fin(R().codigo === 0); else if (!R()) fin(true);
  // lo elegido queda vacío para el próximo mundo (la lista de resultados deja de marcarlo)
  C.nombre = c.nombre || C.nombre; st.items.clear(); st.avisos = []; st.nombre = ''; upd(); if (st.paso === 2) filas(); st.paso = 1;
}
function jugar() { const c = st.creando?.listo; st.creando = null; abrirMundo(c, true); }
function abrirMundo(c, darPlay) {
  if (!c) return; const m = TH().mundosVisibles().find(x => x.id === c.id || x.h?.casa?.id === c.id); if (!m) return B().closePanel();
  TH().elegir(m); if (darPlay) requestAnimationFrame(() => B().panel?.querySelector('#play:not([disabled])')?.click());
}

/* ------------------------------------------------------------------------------------ pegar una lista de mods -- */
// Como el pegar lista de la mesa (mismo parser: renglones, comas, viñetas, links y nombres de .jar), pero contra Modrinth
// y para el loader y la versión elegidos. Busca de a 4 a la vez; el límite de Modrinth lo respeta Rust (modrinth_pedir).
const MAX_LISTA = 300, A_LA_VEZ = 4;
const Lx = () => B().lista;
function abrirPega() {
  if (st.cg === 'vanilla') return;
  st.paso = 2; st.pega = st.pega || {txt: '', filas: null, run: 0, hechos: 0, corriendo: false};
  pintar(); (z.querySelector('#cr-pt') || z.querySelector('.cr-pres'))?.focus();
}
function cuentaPega() {
  const c = {ok: 0, duda: 0, mal: 0};
  for (const r of st.pega.filas || []) { const k = claseFila(r); if (k in c) c[k]++; }
  return c;
}
const claseFila = r => ['ok', 'ya', 'elegido'].includes(r.st) ? 'ok' : ['duda', 'skip'].includes(r.st) ? 'duda' : ['no', 'nover', 'err'].includes(r.st) ? 'mal' : 'esp';
function resumenPega() {
  const c = cuentaPega(), P = st.pega, n = P.filas.length;
  if (P.corriendo) return `Buscando ${P.hechos} de ${n}…`;
  return [`${c.ok} ${c.ok === 1 ? 'agregado' : 'agregados'}`, c.duda ? `${c.duda} para revisar` : '', c.mal ? `${c.mal} sin agregar` : ''].filter(Boolean).join(' · ') + '.';
}
function pegaHtml() {
  const P = st.pega, ld = `${esc(LOADER[st.cg])} ${esc(st.mc)}`;
  let s = `<div class="cr-pega"><h3 class="cr-h3">Pegar lista de mods</h3>`;
  if (!P.filas) return s + `<p class="mp-nota">Uno por renglón o separados por comas. Sirven nombres, links de Modrinth o de CurseForge y nombres de archivos .jar. Busco cada uno para <b>${ld}</b> y sumo solo lo que necesitan.</p>
    <textarea id="cr-pt" class="cr-pt" spellcheck="false" aria-label="Lista de mods" placeholder="sodium&#10;Just Enough Items&#10;https://modrinth.com/mod/jade">${esc(P.txt)}</textarea>
    <div class="mp-fila"><button type="button" class="btn lamp" id="cr-pgo">Buscar y agregar</button><button type="button" class="btn" id="cr-pno">Cancelar</button><span class="mp-nota">Hasta ${MAX_LISTA} mods. Ctrl+Enter también busca.</span></div></div>`;
  const n = P.filas.length, p = n ? P.hechos / n : 1;
  s += `<div class="cr-barra" role="progressbar" aria-label="Mods buscados" aria-valuemin="0" aria-valuemax="${n}" aria-valuenow="${P.hechos}"><i style="width:${p * 100}%;background-size:${p ? 100 / p : 100}% 100%"></i></div>
    <p class="mp-nota cr-presumen" aria-live="polite">${esc(resumenPega())}${P.recortada ? ` Pegaste más de ${MAX_LISTA}: busqué los primeros ${MAX_LISTA}.` : ''}</p>
    ${!P.corriendo && P.chequeo ? `<div class="cr-chequeo" role="status"><span class="lbl">Chequeo previo</span>${P.chequeo.map((c, i) => `<p class="mp-aviso${c.mal ? ' mal' : ''}">${c.html}${c.boton ? ` <button type="button" class="btn" data-chq="${i}">${esc(c.boton)}</button>` : ''}</p>`).join('')}</div>` : ''}
    <div class="cr-pres" role="list" aria-label="Resultado de la lista" tabindex="-1">${P.filas.map(filaPega).join('')}</div>
    <div class="mp-fila"><button type="button" class="btn lamp" id="cr-pok">${P.corriendo ? 'Seguir eligiendo' : 'Listo'}</button><button type="button" class="btn" id="cr-potra">Pegar otra lista</button></div></div>`;
  return s;
}
function filaPega(r, k) {
  const ld = `${esc(LOADER[st.cg])} ${esc(st.mc)}`, t = r.h ? `<b>${esc(r.h.title)}</b>` : '';
  const deps = r.id ? [...st.items.values()].filter(i => i.por.has(r.id)).map(i => esc(i.t)) : [];
  const msg = {wait: 'En la fila…', look: 'Buscando en Modrinth…',
    ok: `Agregué ${t}${deps.length ? ` y lo que necesita: ${deps.slice(0, 3).join(', ')}${deps.length > 3 ? ` y ${deps.length - 3} más` : ''}` : ''}.${r.why ? ' ' + esc(r.why) : ''}`,
    ya: `${t} ya estaba en tu modpack.`, elegido: `Agregué ${t}, el que elegiste.`,
    duda: `No estoy seguro: agregué ${t}. Si no era ese, elegí otro.`, skip: 'No agregué nada de este renglón.',
    no: `No lo encontré en Modrinth${r.cands?.length ? '. ¿Era alguno de estos?' : '. Revisá cómo está escrito.'}`,
    nover: `${t} no tiene versión para ${ld}.${r.hay ? ` Sí hay ${esc(r.hay)}.` : ''}`,
    err: 'Modrinth no contestó. Probá "Pegar otra lista" en un rato.'}[r.st] || '';
  const cls = claseFila(r), ic = {ok: 'check', duda: 'warning-diamond', mal: 'close'}[cls];
  const sel = r.cands?.length && ['duda', 'skip', 'elegido', 'no'].includes(r.st)
    ? `<select data-pk="${k}" aria-label="Elegir el mod para ${esc(r.q)}"><option value="">${r.st0 === 'no' ? 'Elegí uno…' : 'Ninguno'}</option>${r.cands.map(c => `<option value="${esc(c.project_id)}"${c.project_id === r.id ? ' selected' : ''}>${esc(c.title)} · ${miles(c.downloads)}</option>`).join('')}</select>` : '';
  return `<div class="cr-pr ${cls}" role="listitem" id="cr-pr-${k}">${ic ? `<i class="cr-ic ic-${ic}" aria-hidden="true"></i>` : '<i class="cr-ic"></i>'}
    <div><span class="cr-q">${esc(r.q)}</span><small>${msg}</small>${r.choque ? `<small class="cr-choque">Choca con <b>${esc(r.choque)}</b>, según Modrinth: podés quitar uno o crear igual.</small>` : ''}</div>${sel}</div>`;
}
function conectarPega() {
  const P = st.pega, ta = z.querySelector('#cr-pt');
  if (ta) {
    ta.oninput = () => { P.txt = ta.value; };
    ta.onkeydown = e => { if (e.key === 'Enter' && e.ctrlKey) { e.preventDefault(); z.querySelector('#cr-pgo').click(); } };
    z.querySelector('#cr-pgo').onclick = () => {
      P.txt = ta.value;
      const L = Lx().parseList(P.txt).filter(r => !/:\s*$/.test(r.q) && Lx().mkey(r.c).length >= 2);   // los títulos tipo "Mods:" no son mods
      if (!L.length) { anunciar('Pegá al menos un nombre.'); return B().toast('Pegá al menos un nombre de mod.', 4000); }
      P.recortada = L.length > MAX_LISTA;
      P.filas = L.slice(0, MAX_LISTA).map(r => ({q: r.q.replace(/^([-*•·]|\d+[.)])\s*/, ''), c: r.c, st: 'wait'})); P.hechos = 0;
      pintar(); z.querySelector('.cr-pres')?.focus(); correrLista();
    };
    z.querySelector('#cr-pno').onclick = cerrarPega;
    return;
  }
  z.querySelector('#cr-pok').onclick = cerrarPega;
  z.querySelector('#cr-potra').onclick = () => { P.run++; P.corriendo = false; P.filas = null; P.txt = ''; pintar(); z.querySelector('#cr-pt')?.focus(); };
  conectarFilasPega(z.querySelector('.cr-pres'));
  z.querySelectorAll('[data-chq]').forEach(b => b.onclick = () => {
    const c = P.chequeo[+b.dataset.chq]; if (!c) return;
    if (c.quitar) { c.quitar.forEach(id => { quitar(id); P.filas.forEach(r => { if (r.id === id) { r.id = null; r.st = 'skip'; } }); }); anunciar(`Saqué ${c.quitar.length === 1 ? 'el mod de servidor' : 'los mods de servidor'}.`); }
    if (c.ram) { st.ram = c.ram; anunciar(`La memoria quedó en ${c.ram} GB.`); }
    marcarChoques(); P.chequeo = chequeoPrevio(); pintar(); pintarLado();
  });
}
// después de pegar una lista: lo que el arreglador miraría en un mundo ya creado, antes de crearlo
function chequeoPrevio() {
  const L = [...st.items.values()].filter(i => i.tipo === 'mod'), out = [], n = L.length, lista = l => l.slice(0, 4).map(i => `<b>${esc(i.t)}</b>`).join(', ') + (l.length > 4 ? ` y ${l.length - 4} más` : '');
  const serv = L.filter(i => i.cs === 'unsupported');
  if (serv.length) out.push({html: `${lista(serv)} ${serv.length === 1 ? 'es' : 'son'} solo para servidores: en tu juego no hacen nada.`, quitar: serv.map(i => i.id), boton: serv.length === 1 ? 'Sacarlo' : 'Sacarlos'});
  const peleas = conflictos();
  if (peleas.length) out.push({mal: true, html: `${peleas.length === 1 ? 'Hay un conflicto' : `Hay ${peleas.length} conflictos`}: están marcados en rojo en la lista. Podés quitar uno de cada par, o crear igual y probar.`});
  const beta = L.filter(i => { const t = versionDe(i)?.version_type; return t && t !== 'release'; });
  if (beta.length) out.push({html: `${lista(beta)} ${beta.length === 1 ? 'viene' : 'vienen'} en versión de prueba porque no hay una estable para ${esc(LOADER[st.cg])} ${esc(st.mc)}: pueden fallar más.`});
  const pide = Math.min(12, Math.max(3, Math.ceil(2.5 + n * 0.025)));
  if (n >= 20 && pide > st.ramMax) out.push({mal: true, html: `Con ${n} mods conviene darle ${pide} GB de memoria y a tu compu le sobran ${st.ramMax}. Puede andar a tirones: sacá los que no uses.`});
  else if (n >= 20 && st.ram && st.ram < pide) out.push({html: `Le diste ${st.ram} GB de memoria y con ${n} mods conviene ${pide}.`, ram: pide, boton: `Subir a ${pide} GB`});
  if (!out.length) out.push({html: 'Todo en orden: sin conflictos, sin mods de servidor y con memoria suficiente. Las dependencias ya se sumaron solas.'});
  return out;
}
function conectarFilasPega(caja) { caja?.querySelectorAll('[data-pk]').forEach(s => s.onchange = () => elegirCand(+s.dataset.pk, s.value)); }
function cerrarPega() { st.pega = null; pintar(); z.querySelector('#cr-q')?.focus(); buscar(true); }
// redibuja un renglón, la barra y el resumen sin tocar el resto (la lista puede tener cientos)
function pintarFila(k) {
  const v = z?.querySelector('#cr-pr-' + k); if (!v || !st.pega?.filas) return;
  const foco = document.activeElement?.dataset?.pk === String(k);
  v.outerHTML = filaPega(st.pega.filas[k], k); conectarFilasPega(z.querySelector('#cr-pr-' + k));
  if (foco) z.querySelector(`[data-pk="${k}"]`)?.focus();
}
function pintarProg() {
  const P = st.pega; if (!P?.filas || !z) return; const n = P.filas.length, p = n ? P.hechos / n : 1;
  const b = z.querySelector('.cr-pega .cr-barra'); if (b) { b.setAttribute('aria-valuenow', P.hechos); const i = b.firstElementChild; i.style.width = p * 100 + '%'; i.style.backgroundSize = (p ? 100 / p : 100) + '% 100%'; }
  const r = z.querySelector('.cr-presumen'); if (r) r.textContent = resumenPega() + (P.recortada ? ` Pegaste más de ${MAX_LISTA}: busqué los primeros ${MAX_LISTA}.` : '');
  const ok = z.querySelector('#cr-pok'); if (ok) ok.textContent = P.corriendo ? 'Seguir eligiendo' : 'Listo';
}
let ladoPend = 0;
const pedirLado = () => { if (ladoPend) return; ladoPend = requestAnimationFrame(() => { ladoPend = 0; pintarLado(); }); };

async function correrLista() {
  const P = st.pega, run = ++P.run, L = P.filas; let sig = 0;
  P.corriendo = true; st.avisos = st.avisos.filter(a => !a.mal); st.ocupado++; pintarLado();
  const uno = async () => {
    while (sig < L.length) {
      const k = sig++, r = L[k]; if (run !== P.run || !vivo()) return;
      r.st = 'look'; pintarFila(k);
      try { await resolverFila(r); } catch (e) { r.st = 'err'; }
      if (run !== P.run) return;
      P.hechos++; pintarFila(k); pintarProg(); pedirLado();
    }
  };
  try { await Promise.all(Array.from({length: Math.min(A_LA_VEZ, L.length)}, uno)); } finally { st.ocupado--; }
  if (run !== P.run || !vivo()) return pedirLado();
  P.corriendo = false; marcarChoques(); P.chequeo = chequeoPrevio(); pintar(); pintarLado();
  anunciar('Terminé la lista: ' + resumenPega());
}
const claves = h => { const m = Lx().mkey, t = m(h.title); return [t, m(h.slug), t.replace(/^the/, ''), t.replace(/api$/, ''), m(h.title.replace(/\s*[([].*?[)\]]\s*/g, ' '))]; };
const distancia = (k, h) => Math.min(Lx().lev(k, Lx().mkey(h.title)), Lx().lev(k, Lx().mkey(h.slug)));
const parecido = (k, h) => { const n = Lx().mkey(h.title); return distancia(k, h) <= Math.max(1, Math.floor(k.length / 4)) || (k.length >= 4 && n.includes(k)); };
// dónde sí existe: con qué loaders anda en esta versión de Minecraft y en qué versiones anda con este loader (de sus versiones de verdad)
const NOM_LD = {neoforge: 'NeoForge', forge: 'Forge', fabric: 'Fabric', quilt: 'Quilt'};
async function dondeHay(h) {
  let vs = []; try { vs = await MR(`/project/${enc(h.project_id || h.id)}/version?include_changelog=false`) || []; } catch (e) {}
  const num = v => v.split('.').map(Number), cmp = (a, b) => { const x = num(a), y = num(b); for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (y[i] || 0) - (x[i] || 0); return 0; };
  const ld = [...new Set(vs.filter(v => v.game_versions.includes(st.mc)).flatMap(v => v.loaders))].filter(l => NOM_LD[l]).map(l => NOM_LD[l]);
  const mc = [...new Set(vs.filter(v => v.loaders.some(l => tipos().includes(l))).flatMap(v => v.game_versions))].filter(v => /^\d+\.\d+(\.\d+)?$/.test(v)).sort(cmp).slice(0, 3);
  return [ld.length ? `para Minecraft ${st.mc} en ${ld.join(' y ')}` : '', mc.length ? `en ${LOADER[st.cg]} para Minecraft ${mc.join(', ')}` : ''].filter(Boolean).join(', y ');
}
async function resolverFila(r) {
  const L = Lx(), k0 = L.mkey(r.c), al = L.MALIAS[k0], q = al ? al[0] : r.c, k = L.mkey(q);
  const compat = [['project_type:mod'], ['versions:' + st.mc], tipos().map(l => 'categories:' + l)];
  const cerca = l => l.filter(h => parecido(k, h)).sort((a, b) => distancia(k, a) - distancia(k, b));
  const hs = (await MR(`/search?query=${enc(q)}&limit=6&index=relevance&facets=${enc(compat)}`))?.hits || [];
  let elegido = hs.find(h => claves(h).includes(k));
  if (elegido) { r.st = 'ok'; r.why = al?.[1]; r.cands = hs; }
  else {
    // ¿existe con ese nombre, pero para otra versión o loader?
    const todo = (await MR(`/search?query=${enc(q)}&limit=5&index=relevance&facets=${enc([['project_type:mod']])}`))?.hits || [];
    const ot = todo.find(h => claves(h).includes(k));
    if (ot) { r.st = r.st0 = 'nover'; r.h = ot; r.hay = await dondeHay(ot); return; }
    let c = cerca(hs);
    if (!c.length) {
      // mal escrito ("Sodum Extra"): la búsqueda de Modrinth no perdona errores, pero sí encuentra por cada palabra y por su principio
      const ws = q.toLowerCase().split(/[^a-z0-9']+/).filter(w => w.length >= 3);
      const qs = [...new Set(ws.concat(ws.map(w => w.slice(0, 3))))].filter(x => x !== q.toLowerCase()).slice(0, 4), vistos = new Map();
      for (const x of qs) for (const h of (await MR(`/search?query=${enc(x)}&limit=10&index=relevance&facets=${enc(compat)}`))?.hits || []) vistos.set(h.project_id, h);
      c = cerca([...vistos.values()]);
    }
    if (c.length) { elegido = c[0]; r.st = 'duda'; r.cands = [...c, ...hs.filter(h => !c.includes(h))].slice(0, 5); }
    else {
      const o2 = cerca(todo)[0];
      if (o2) { r.st = r.st0 = 'nover'; r.h = o2; r.hay = await dondeHay(o2); return; }
      r.st = r.st0 = 'no'; r.cands = hs.slice(0, 4); return;
    }
  }
  r.st0 = r.st; r.h = elegido;
  if (st.items.get(elegido.project_id)?.propio) { r.st = 'ya'; return; }
  if (await agregar(elegido, 'mod', null, true)) r.id = elegido.project_id;
  else { r.st = 'nover'; r.hay = await dondeHay(elegido); }
}
// el selector de un renglón dudoso: cambia el mod que se agregó (o lo saca)
async function elegirCand(k, pid) {
  const r = st.pega?.filas?.[k]; if (!r) return;
  if (r.id) { quitar(r.id); r.id = null; }
  if (!pid) { r.st = r.st0 === 'no' ? 'no' : 'skip'; r.h = r.st0 === 'no' ? null : r.h; }
  else {
    const h = r.cands.find(c => c.project_id === pid); r.h = h; r.st = 'look'; pintarFila(k);
    const ok = await ocupado(() => agregar(h, 'mod', null, true));
    if (ok) { r.id = pid; r.st = 'elegido'; } else { r.st = 'nover'; r.hay = await dondeHay(h); }
  }
  marcarChoques(); pintarFila(k); pintarProg(); pintarLado();
  anunciar(r.id ? `Agregué ${r.h.title}.` : 'No agregué nada de ese renglón.');
}
function marcarChoques() {
  const F = st.pega?.filas; if (!F) return; F.forEach(r => { r.choque = ''; });
  for (const [a, b] of conflictos()) for (const r of F) { if (r.id === a.id) r.choque = b.t; else if (r.id === b.id) r.choque = a.t; }
}

// desde Importar: una lista de mods (pegada o de un .txt) va al "Pegar lista de mods" del creador, ya cargada
export async function pegarLista(texto) {
  await abrirCreador();
  if (st.cg === 'vanilla') { st.cg = st.cargs?.find(x => x.id === 'fabric')?.id || st.cargs?.[0]?.id || 'vanilla'; }
  if (st.cg === 'vanilla') { B().toast('Para sumar mods elegí Fabric o NeoForge en «Tipo de mundo».', 6000); return; }
  st.paso = 2; st.pega = {txt: String(texto).slice(0, 60000), filas: null, run: 0, hechos: 0, corriendo: false};
  pintar(); z.querySelector('#cr-pt')?.focus();
  B().toast(`Cargué la lista para ${LOADER[st.cg]} ${st.mc}. Revisá el tipo de mundo en el paso 1 y tocá «Buscar y agregar».`, 7000);
}
