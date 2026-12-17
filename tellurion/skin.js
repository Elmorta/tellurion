// Skins propias (relojero con antiparras y delantal, etc.) pintadas en un canvas de 64x64. Sin 3D: la usa también el modo liviano.
function J(r, g, b, v = 10) { const k = () => Math.round((Math.random() * 2 - 1) * v); return `rgb(${r + k()},${g + k()},${b + k()})`; }
function pinta(x, rect, col, v) { const [a, b, w, h] = rect; for (let i = 0; i < w; i++) for (let j = 0; j < h; j++) { x.fillStyle = J(...col, v); x.fillRect(a + i, b + j, 1, 1); } }

// skins propias de ejemplo: [nombre, piel, pelo, camisa, delantal/abrigo, pantalón, botas, antiparras]
export const SKINS = [
  ['Relojero', [222, 170, 132], [86, 54, 30], [232, 228, 218], [112, 70, 40], [60, 52, 70], [50, 34, 24], true],
  ['Exploradora', [198, 140, 104], [40, 28, 20], [70, 110, 70], [140, 110, 70], [90, 70, 50], [60, 40, 26], false],
  ['Herrera', [150, 100, 70], [200, 70, 40], [90, 90, 100], [60, 60, 66], [50, 50, 58], [30, 30, 34], true],
  ['Astrónomo', [230, 190, 160], [220, 220, 228], [40, 50, 110], [70, 60, 140], [40, 40, 70], [30, 26, 40], false],
];
export function pintarSkin(k = 0) {
  const [, piel, pelo, camisa, delantal, pant, botas, anti] = SKINS[k] || SKINS[0];
  const c = document.createElement('canvas'); c.width = c.height = 64; const x = c.getContext('2d');
  // cabeza: piel, pelo arriba y atrás, flequillo, ojos, antiparras
  pinta(x, [0, 8, 32, 8], piel, 6); pinta(x, [8, 0, 8, 8], pelo); pinta(x, [24, 8, 8, 8], pelo);
  pinta(x, [0, 8, 8, 3], pelo); pinta(x, [16, 8, 8, 3], pelo); pinta(x, [8, 8, 8, 2], pelo);
  x.fillStyle = '#fff'; x.fillRect(9, 12, 2, 1); x.fillRect(13, 12, 2, 1); x.fillStyle = '#2b3a5a'; x.fillRect(10, 12, 1, 1); x.fillRect(13, 12, 1, 1);
  pinta(x, [8, 14, 8, 1], [150, 96, 70], 6);
  if (anti) {  // antiparras en la capa de arriba (sombrero): banda de cuero y dos lentes
    pinta(x, [32, 10, 32, 2], [70, 46, 28], 6); x.fillStyle = '#5fd8d8'; x.fillRect(41, 10, 2, 2); x.fillRect(45, 10, 2, 2);
    x.fillStyle = '#c9a23a'; x.fillRect(40, 10, 1, 2); x.fillRect(43, 10, 1, 2); x.fillRect(44, 10, 1, 2); x.fillRect(47, 10, 1, 2);
  }
  // torso: camisa y delantal al frente
  pinta(x, [16, 16, 24, 16], camisa, 6); pinta(x, [20, 20, 8, 12], delantal); pinta(x, [22, 20, 4, 2], camisa, 4);
  x.fillStyle = '#c9a23a'; x.fillRect(21, 26, 1, 1); x.fillRect(26, 26, 1, 1);
  // brazos: mangas y manos (derecho y, en 64x64, izquierdo)
  for (const [ax, ay] of [[40, 16], [32, 48]]) { pinta(x, [ax, ay, 16, 16], camisa, 6); pinta(x, [ax, ay + 13, 16, 3], piel, 6); pinta(x, [ax + 8, ay, 4, 4], piel, 6); }
  // piernas: pantalón y botas
  for (const [lx, ly] of [[0, 16], [16, 48]]) { pinta(x, [lx, ly, 16, 16], pant); pinta(x, [lx, ly + 12, 16, 4], botas, 6); pinta(x, [lx + 8, ly, 4, 4], botas, 6); }
  return c;
}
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
