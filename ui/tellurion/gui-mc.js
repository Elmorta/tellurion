// GUI de Minecraft con los sprites del propio juego (client.jar, se leen en el momento; no vienen en Tellurion):
// botones de piedra, campos de texto y el fondo de inventario, como nine-slice (border-image en tellurion.css).
// Mientras no hay jar, el CSS usa los colores del botón de Minecraft como respaldo.
const inv = window.__TAURI__?.core?.invoke;
const G = 'assets/minecraft/textures/gui/';
const S = {boton: 'sprites/widget/button', 'boton-hi': 'sprites/widget/button_highlighted', 'boton-off': 'sprites/widget/button_disabled',
  campo: 'sprites/widget/text_field', 'campo-hi': 'sprites/widget/text_field_highlighted', panel: 'demo_background',
  // creador de mundos: pestañas, slider, barra de experiencia (progreso) y la lupa del buscador
  tab: 'sprites/widget/tab', 'tab-sel': 'sprites/widget/tab_selected', 'tab-hi': 'sprites/widget/tab_highlighted',
  slider: 'sprites/widget/slider', manija: 'sprites/widget/slider_handle', 'manija-hi': 'sprites/widget/slider_handle_highlighted',
  xp: 'sprites/hud/experience_bar_background', 'xp-lleno': 'sprites/hud/experience_bar_progress', lupa: 'sprites/icon/search'};
const recortar = (src, w, h) => new Promise(ok => { const i = new Image(); i.onload = () => { const c = document.createElement('canvas'); c.width = w; c.height = h;
  c.getContext('2d').drawImage(i, 0, 0); ok(c.toDataURL()); }; i.onerror = () => ok(null); i.src = src; });
export async function cargarGui(n = 0) {
  const k = Object.keys(S); let v = [];
  try { v = inv ? await inv('mc_leer', {rutas: k.map(x => G + S[x] + '.png')}) : []; } catch (e) { v = []; }
  if (!v[0] || !v[5]) { if (inv && n < 90) setTimeout(() => cargarGui(n + 1), 4000); return false; }   // el jar todavía se está bajando
  const r = document.documentElement.style;
  v[5] = await recortar(v[5], 248, 166);   // el fondo de inventario ocupa 248x166 dentro de una hoja de 256x256
  k.forEach((x, i) => v[i] && r.setProperty('--mc-' + x, `url("${v[i]}")`));
  document.body.classList.add('gui-mc'); return true;
}
