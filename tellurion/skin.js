// Skins de Minecraft. Ninguna propia: las de fábrica son las 9 que trae el juego (client.jar, se leen en el momento con mc_leer),
// y la cuenta de Microsoft trae la suya. Sin jar todavía, no hay skins de fábrica (queda "Subir skin").
export const DEFECTO = [['steve', 'wide', 'Steve'], ['alex', 'slim', 'Alex'], ['ari', 'wide', 'Ari'], ['efe', 'wide', 'Efe'], ['kai', 'wide', 'Kai'],
  ['makena', 'wide', 'Makena'], ['noor', 'wide', 'Noor'], ['sunny', 'wide', 'Sunny'], ['zuri', 'wide', 'Zuri']];
const inv = window.__TAURI__?.core?.invoke;
const cargar = src => new Promise(ok => { const i = new Image(); i.onload = () => ok(i); i.onerror = () => ok(null); i.src = src; });
let cache = null;
// [{id, name, modelo ('clasico'|'fino'), cv (canvas 64x64)}], o [] si todavía no hay jar
export function skinsDelJar() {
  return cache ??= (async () => {
    let v = [];
    try { v = inv ? await inv('mc_leer', {rutas: DEFECTO.map(([id, m]) => `assets/minecraft/textures/entity/player/${m}/${id}.png`)}) : []; } catch (e) { v = []; }
    const r = [];
    for (let i = 0; i < DEFECTO.length; i++) {
      const img = v[i] && await cargar(v[i]); if (!img) continue;
      const cv = document.createElement('canvas'); cv.width = cv.height = 64; cv.getContext('2d').drawImage(img, 0, 0);
      r.push({id: DEFECTO[i][0], name: DEFECTO[i][2], modelo: DEFECTO[i][1] === 'slim' ? 'fino' : 'clasico', cv});
    }
    if (!r.length) cache = null;   // se vuelve a probar cuando el jar ya esté
    return r;
  })();
}
// la skin de fábrica k (Steve si no se dice) cuando esté; null sin jar
export async function skinDeFabrica(k = 0) { const L = await skinsDelJar(); return (L[k] || L[0])?.cv || null; }
// la figura de frente (cabeza, torso, brazos y piernas) en un canvas de 16x32, para el modo liviano
export function figura(img) {
  const c = document.createElement('canvas'); c.width = 16; c.height = 32; const x = c.getContext('2d'); x.imageSmoothingEnabled = false;
  const nueva = img.height >= 64, d = (sx, sy, w, h, dx, dy, espejo) => { if (!espejo) { x.drawImage(img, sx, sy, w, h, dx, dy, w, h); return; } x.save(); x.translate(dx + w, dy); x.scale(-1, 1); x.drawImage(img, sx, sy, w, h, 0, 0, w, h); x.restore(); };
  d(8, 8, 8, 8, 4, 0); d(40, 8, 8, 8, 4, 0);                        // cara y capa de arriba
  d(20, 20, 8, 12, 4, 8);                                           // torso
  d(44, 20, 4, 12, 0, 8); nueva ? d(36, 52, 4, 12, 12, 8) : d(44, 20, 4, 12, 12, 8, true);   // brazos
  d(4, 20, 4, 12, 4, 20); nueva ? d(20, 52, 4, 12, 8, 20) : d(4, 20, 4, 12, 8, 20, true);     // piernas
  return c;
}
