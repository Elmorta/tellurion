// Opciones avanzadas de un mundo (0.6.0, "más libre"): argumentos de Java y del juego, resolución, Java propio,
// la carpeta del juego a elección y los archivos de config editables desde la app (o abrir la carpeta).
// Mismos componentes que el resto de los paneles: GUI del juego y colores del chat de Minecraft.
const B = () => window.__bosque, esc = s => B().esc(String(s ?? ''));
const inv = (c, a) => window.__TAURI__.core.invoke(c, a);
let el = null, h = null, cfg = {}, cfgs = null, abierto = null, filtro = '';
const vivo = () => el && el.isConnected && B().panel === el;

export async function abrir(casa) {
  h = casa; cfgs = null; abierto = null; filtro = '';
  el = B().openPanel(B().head('Avanzado: ' + esc(h.name), 'para quien sabe lo que toca') + '<div class="av"></div>', '', 'house');
  el.classList.add('avanzado');
  try { cfg = await inv('casa_config', {id: h.casa.id}); } catch (e) { cfg = {}; }
  pintar();
  inv('casa_configs', {id: h.casa.id}).then(r => { cfgs = r; if (vivo()) pintar(); }, () => { cfgs = {archivos: []}; if (vivo()) pintar(); });
}

function pintar() {
  if (!vivo()) return; const z = el.querySelector('.av');
  if (abierto) return editor(z);
  const L = (cfgs?.archivos || []).filter(a => !filtro || a.ruta.toLowerCase().includes(filtro.toLowerCase()));
  z.innerHTML = `<p class="mp-nota">Todo es opcional: vacío es lo de siempre. Si algo deja de andar, borralo y guardá.</p>
    <label class="lbl" for="av-jvm">Argumentos de Java</label>
    <input class="in" id="av-jvm" spellcheck="false" autocomplete="off" placeholder="-XX:+UseZGC -Dalgo=valor" value="${esc(cfg.jvmArgs || '')}">
    <label class="lbl" for="av-game">Argumentos del juego</label>
    <input class="in" id="av-game" spellcheck="false" autocomplete="off" placeholder="--fullscreen" value="${esc(cfg.gameArgs || '')}">
    <span class="lbl" id="av-res-l">Tamaño de la ventana al abrir</span>
    <div class="mp-fila" role="group" aria-labelledby="av-res-l"><input class="in av-num" id="av-ancho" inputmode="numeric" aria-label="Ancho" placeholder="ancho" value="${cfg.ancho || ''}"><span>×</span><input class="in av-num" id="av-alto" inputmode="numeric" aria-label="Alto" placeholder="alto" value="${cfg.alto || ''}"><span class="mp-nota">Vacío: el de siempre.</span></div>
    <span class="lbl">Java</span>
    <div class="mp-fila"><span class="cr-java">${cfg.javaExe ? esc(cfg.javaExe) : 'Automático: Tellurion usa el que pide esta versión.'}</span><button type="button" class="btn" id="av-java">Elegir java.exe…</button>${cfg.javaExe ? '<button type="button" class="btn" id="av-java0">Automático</button>' : ''}</div>
    <div class="mp-fila"><button type="button" class="btn lamp" id="av-ok">Guardar</button></div>
    <span class="lbl">Carpeta del juego</span>
    <div class="mp-fila"><span class="cr-java">${esc(h.casa.carpetaJuego || cfgs?.carpeta || '')}</span><button type="button" class="btn" id="av-abrir">Abrir</button></div>
    <div class="mp-fila"><button type="button" class="btn" id="av-carp">Usar otra carpeta…</button><label class="ar-si"><input type="checkbox" id="av-mover" checked> llevar lo que hay</label>${cfg.carpetaJuego ? '<button type="button" class="btn" id="av-carp0">Volver a la de siempre</button>' : ''}</div>
    <p class="mp-nota">Con «llevar lo que hay», la carpeta nueva tiene que estar vacía. Si queda en otro disco, copio todo y la vieja queda como estaba. Las carpetas de red no sirven.</p>
    <span class="lbl">Archivos de config</span>
    <div class="mp-fila"><input class="in" id="av-buscar" type="search" placeholder="Buscar un archivo (ej.: sodium, jei)" aria-label="Buscar un archivo de config" value="${esc(filtro)}" autocomplete="off"><button type="button" class="btn" id="av-cfgdir">Abrir la carpeta config</button></div>
    ${cfgs === null ? '<p class="mp-nota">Buscando archivos…</p>' : !L.length ? `<p class="mp-nota">${filtro ? 'Ninguno se llama así.' : 'Este mundo no tiene archivos de config todavía: aparecen cuando abrís el juego una vez.'}</p>`
      : `<div class="cr-pres av-lista" role="list" aria-label="Archivos de config">${L.slice(0, 200).map(a => `<button type="button" class="cr-pr av-f" role="listitem" data-f="${esc(a.ruta)}"><div><span class="cr-q">${esc(a.ruta)}</span><small>${a.kb} KB</small></div></button>`).join('')}</div>${L.length > 200 ? `<p class="mp-nota">Hay ${L.length}: buscá para achicar la lista.</p>` : ''}`}`;
  const $ = s => z.querySelector(s);
  $('#av-ok').onclick = guardar;
  $('#av-java').onclick = async () => { const r = await inv('elegir', {titulo: 'Elegí el java.exe', filtro: 'Java (java.exe;javaw.exe)|java.exe;javaw.exe', carpeta: false}).catch(() => null); if (r) { await ajustar({javaExe: r}); } };
  if ($('#av-java0')) $('#av-java0').onclick = () => ajustar({javaExe: ''});
  $('#av-abrir').onclick = () => inv('abrir_carpeta', {ruta: h.casa.carpetaJuego || cfgs?.carpeta}).catch(e => B().toast(String(e), 5000));
  $('#av-cfgdir').onclick = () => inv('abrir_carpeta', {ruta: (h.casa.carpetaJuego || cfgs?.carpeta) + '\\config'}).catch(() => B().toast('Todavía no hay carpeta config: aparece cuando abrís el juego una vez.', 5000));
  $('#av-carp').onclick = async () => { const r = await inv('elegir', {titulo: 'Elegí la carpeta para el juego', filtro: null, carpeta: true}).catch(() => null); if (r) carpeta(r, $('#av-mover').checked); };
  if ($('#av-carp0')) $('#av-carp0').onclick = () => carpeta('', $('#av-mover').checked);
  const bu = $('#av-buscar'); bu.oninput = () => { filtro = bu.value; pintar(); };
  z.querySelectorAll('[data-f]').forEach(b => b.onclick = () => abrirArchivo(b.dataset.f));
  if (document.activeElement === document.body && filtro) bu.focus();
  if (filtro) { bu.focus(); bu.setSelectionRange(filtro.length, filtro.length); }
}

async function ajustar(cambios) {
  try { await inv('casa_ajustes', {id: h.casa.id, cambios}); cfg = await inv('casa_config', {id: h.casa.id}); B().toast('Guardado. Vale la próxima vez que abras el juego.', 4000); }
  catch (e) { B().toast(String(e), 6000); }
  pintar();
}
function guardar() {
  const $ = s => el.querySelector(s), n = s => { const v = parseInt($(s).value, 10); return v > 0 ? v : 0; };
  const ancho = n('#av-ancho'), alto = n('#av-alto');
  if ((ancho > 0) !== (alto > 0)) return B().toast('Poné el ancho y el alto, o dejá los dos vacíos.', 5000);
  ajustar({jvmArgs: $('#av-jvm').value, gameArgs: $('#av-game').value, ancho, alto});
}
async function carpeta(ruta, mover) {
  if (window.__bosque.RUN?.[h.casa.id]?.activo) return B().toast(`Cerrá el juego de ${h.name} primero.`, 5000);
  B().toast(mover ? 'Llevando el juego a la carpeta nueva…' : 'Cambiando la carpeta…', 4000);
  try {
    const r = await inv('casa_carpeta_juego', {id: h.casa.id, nueva: ruta, mover});
    h.casa.carpetaJuego = r.carpeta; cfg = await inv('casa_config', {id: h.casa.id}); cfgs = null;
    B().toast(r.copiada ? 'Listo: copié todo a la carpeta nueva. La vieja quedó como estaba, por si acaso.' : 'Listo: el juego ahora usa esa carpeta.', 7000);
    inv('casa_configs', {id: h.casa.id}).then(x => { cfgs = x; if (vivo()) pintar(); });
  } catch (e) { B().toast(String(e), 8000); }
  pintar();
}

/* ------------------------------------------------------------------------------------------- editar un archivo -- */
async function abrirArchivo(ruta) {
  try { abierto = {ruta, texto: await inv('casa_config_leer', {id: h.casa.id, ruta}), cambio: false}; }
  catch (e) { return B().toast(String(e), 6000); }
  pintar();
}
function editor(z) {
  z.innerHTML = `<span class="lbl">${esc(abierto.ruta)}</span>
    <textarea class="cr-pt av-ed" id="av-ed" spellcheck="false" aria-label="Contenido de ${esc(abierto.ruta)}">${esc(abierto.texto)}</textarea>
    <p class="mp-nota">La primera vez que guardás queda una copia al lado (.antes-de-tellurion). Los cambios valen la próxima vez que abras el juego.</p>
    <div class="mp-fila"><button type="button" class="btn lamp" id="av-eok">Guardar</button><button type="button" class="btn" id="av-eno">Volver sin guardar</button></div>`;
  const ta = z.querySelector('#av-ed'); ta.focus();
  ta.onkeydown = e => { if (e.key === 's' && e.ctrlKey) { e.preventDefault(); z.querySelector('#av-eok').click(); } };
  z.querySelector('#av-eno').onclick = () => { abierto = null; pintar(); };
  z.querySelector('#av-eok').onclick = async () => {
    try { await inv('casa_config_guardar', {id: h.casa.id, ruta: abierto.ruta, texto: ta.value}); B().toast(`Guardé ${abierto.ruta}.`, 4000); abierto = null; pintar(); }
    catch (e) { B().toast(String(e), 8000); }
  };
}
