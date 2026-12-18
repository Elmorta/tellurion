// El arreglador de un mundo propio (0.5.0): revisa los mods sin abrir el juego (casa_diagnostico, en Rust) y aplica los
// arreglos elegidos (casa_reparar). Antes de tocar nada guarda cómo estaban los mods; lo que saca va a mods-desactivados.
// Se ve con los mismos componentes que el resultado de "Pegar lista de mods": lista negra del juego, colores del chat
// de Minecraft e íconos de Pixelarticons (MIT).
const B = () => window.__bosque, esc = s => B().esc(String(s ?? ''));
const inv = (c, a) => window.__TAURI__.core.invoke(c, a);
let el = null, h = null, D = null, elegidos = [], fin = null, ocupado = false, opts = {};
const vivo = () => el && el.isConnected && B().panel === el;

export async function abrir(casa, o = {}) {
  h = casa; opts = o; D = null; fin = null; ocupado = false;
  el = B().openPanel(B().head('Arreglar ' + esc(h.name), o.caida ? 'el juego se cayó' : 'reviso los mods sin abrir el juego') + '<div class="ar"></div>', '', 'house');
  el.classList.add('arreglador');
  pintar();
  try { D = await inv('casa_diagnostico', {id: h.casa.id, desde: o.desde || null}); }
  catch (e) { D = {error: String(e)}; }
  elegidos = (D.problemas || []).map(p => p.arreglos?.length ? 0 : -1);   // por defecto, el primer arreglo de cada uno
  if (vivo()) pintar();
}

function fila(p, k) {
  const ic = p.estado === 'mal' ? 'close' : 'warning-diamond', A = p.arreglos || [];
  const ctl = !A.length ? '' : A.length > 1 || A[0].elegir
    ? `<select data-ar="${k}" aria-label="Qué hago con: ${esc(p.titulo)}">${A.map((a, i) => `<option value="${i}"${elegidos[k] === i ? ' selected' : ''}>${esc(a.texto)}</option>`).join('')}<option value="-1"${elegidos[k] === -1 ? ' selected' : ''}>No tocar</option></select>`
    : `<label class="ar-si"><input type="checkbox" data-ar="${k}" ${elegidos[k] === 0 ? 'checked' : ''}> ${esc(A[0].texto)}</label>`;
  return `<div class="cr-pr ${p.estado === 'mal' ? 'mal' : 'duda'}" role="listitem"><i class="cr-ic ic-${ic}" aria-hidden="true"></i><div><span class="cr-q">${esc(p.titulo)}</span><small>${esc(p.detalle)}</small></div>${ctl}</div>`;
}

function pintar() {
  if (!vivo()) return; const z = el.querySelector('.ar');
  let s = '';
  if (!D) s = `<p class="lead">Revisando los mods de ${esc(h.name)}: cada archivo contra Modrinth, dependencias, versiones y el último error.</p><div class="cr-barra sin" role="progressbar" aria-label="Revisando"><i style="width:100%"></i></div>`;
  else if (D.error) s = `<p class="mp-aviso mal" role="alert">${esc(D.error)}</p><div class="mp-fila"><button type="button" class="btn" data-close>Cerrar</button></div>`;
  else if (fin) {
    s = `<p class="lead">${fin.hechos.length ? `<b>Listo: hice ${fin.hechos.length} ${fin.hechos.length === 1 ? 'arreglo' : 'arreglos'}.</b>` : 'No cambié nada.'}</p>`;
    if (fin.hechos.length) s += `<ul class="ar-hechos">${fin.hechos.map(t => `<li>${esc(t)}</li>`).join('')}</ul>`;
    if (fin.errores.length) s += `<p class="mp-aviso mal" role="alert">No pude: ${esc(fin.errores.join(' · '))}</p>`;
    s += `<p class="mp-nota">Los mods que saqué están en la carpeta <b>mods-desactivados</b> del mundo, no se borraron. Si algo quedó peor, "Volver como estaba" deja los mods como antes de arreglar.</p>
      <div class="mp-fila"><button type="button" class="btn lamp" id="ar-jugar">Jugar</button><button type="button" class="btn" id="ar-volver" ${fin.foto ? '' : 'disabled'}>Volver como estaba</button><button type="button" class="btn" id="ar-dir">Ver los desactivados</button><button type="button" class="btn" id="ar-otra">Revisar de nuevo</button></div>`;
  } else {
    const P = D.problemas || [], n = elegidos.filter(x => x >= 0).length;
    s = P.length ? `<p class="lead"><b>${P.length === 1 ? 'Encontré una cosa' : `Encontré ${P.length} cosas`} para arreglar</b> en los ${D.mods} mods (${D.cargador} ${esc(D.minecraft)}).</p>`
      : `<p class="lead"><b>Todo en orden.</b> Revisé los ${D.mods} mods (${D.conocidos} están en Modrinth): no faltan dependencias, no hay repetidos ni mods de otra versión, y el último inicio no dejó errores.</p>`;
    if (P.length) s += `<div class="cr-pres ar-lista" role="list" aria-label="Problemas encontrados">${P.map(fila).join('')}</div>
      <p class="mp-nota">Antes de tocar nada guardo cómo están los mods. Lo que saco va a la carpeta mods-desactivados: no se borra nada.</p>
      <div class="mp-fila"><button type="button" class="btn lamp" id="ar-ok" ${n && !ocupado ? '' : 'disabled'}>${ocupado ? 'Arreglando…' : `Arreglar${n ? ` (${n})` : ''}`}</button><button type="button" class="btn" data-close>Cerrar</button></div>`;
    else s += `<div class="mp-fila"><button type="button" class="btn lamp" id="ar-jugar">Jugar</button><button type="button" class="btn" data-close>Cerrar</button></div>`;
    if (D.mods > D.conocidos && P.length) s += `<p class="mp-nota">${D.mods - D.conocidos} ${D.mods - D.conocidos === 1 ? 'mod no está' : 'mods no están'} en Modrinth: de esos solo reviso que el archivo esté sano.</p>`;
  }
  z.innerHTML = s; conectar(z);
}

function conectar(z) {
  el.querySelectorAll('[data-close]').forEach(b => b.onclick = () => B().closePanel());
  z.querySelectorAll('select[data-ar]').forEach(x => x.onchange = () => { elegidos[+x.dataset.ar] = +x.value; pintarBoton(z); });
  z.querySelectorAll('input[data-ar]').forEach(x => x.onchange = () => { elegidos[+x.dataset.ar] = x.checked ? 0 : -1; pintarBoton(z); });
  const ok = z.querySelector('#ar-ok'); if (ok) { ok.onclick = arreglar; setTimeout(() => ok.focus(), 30); }
  const j = z.querySelector('#ar-jugar'); if (j) j.onclick = () => { B().openHouse(h); requestAnimationFrame(() => B().panel?.querySelector('#play:not([disabled])')?.click()); };
  const v = z.querySelector('#ar-volver'); if (v) v.onclick = async () => {
    v.disabled = true;
    try { await inv('casa_volver', {id: h.casa.id, ts: fin.foto}); B().toast('Los mods quedaron como antes de arreglar.', 5000); abrir(h, {}); }
    catch (e) { v.disabled = false; B().toast(String(e), 7000); }
  };
  const d = z.querySelector('#ar-dir'); if (d) d.onclick = () => inv('abrir_carpeta', {ruta: fin.apartados}).catch(() => B().toast('Todavía no hay mods desactivados.', 4000));
  const o = z.querySelector('#ar-otra'); if (o) o.onclick = () => abrir(h, {});
}
function pintarBoton(z) { const b = z.querySelector('#ar-ok'), n = elegidos.filter(x => x >= 0).length; if (b) { b.disabled = !n; b.textContent = `Arreglar${n ? ` (${n})` : ''}`; } }

async function arreglar() {
  const r = B().RUN?.[h.casa.id];
  if (r && r.activo) return B().toast('El juego de este mundo está abierto o instalando: cerralo y probá de nuevo.', 6000);
  const A = (D.problemas || []).flatMap((p, k) => elegidos[k] >= 0 ? [{...p.arreglos[elegidos[k]], texto: `${p.titulo}: ${p.arreglos[elegidos[k]].texto.replace(/^\S+/, w => w.toLowerCase())}`}] : []);
  // dos arreglos sobre el mismo archivo (p. ej. un culpable del crash que además es de otra versión): va el primero
  const vistos = new Set(), lista = A.filter(a => { const k = a.viejo || a.archivo; if (!k) return true; if (vistos.has(k)) return false; vistos.add(k); return true; });
  ocupado = true; pintar();
  try { fin = await inv('casa_reparar', {id: h.casa.id, arreglos: lista}); }
  catch (e) { fin = {hechos: [], errores: [String(e)], foto: 0}; }
  ocupado = false; if (h.th) { h.th.mods = undefined; h.th.hist = undefined; }
  if (vivo()) pintar();
}
