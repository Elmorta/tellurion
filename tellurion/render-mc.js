// carteles de madera estilo Minecraft para los nombres de los mundos (textura nítida, sin filtrado)
const W = 256, H = 80;
function vetas(x) {   // tablón de roble oscuro, siempre igual (sin azar)
  x.fillStyle = '#5a3d22'; x.fillRect(0, 0, W, H);
  for (let y = 4; y < H - 4; y += 2) { const k = (y * 37) % 11; if (k < 3) { x.fillStyle = k ? '#4a3019' : '#6b4a2a'; for (let i = (y * 13) % 40; i < W; i += 40 + (y * 7) % 30) x.fillRect(i, y, 18 + (i * 3) % 22, 2); } }
  x.fillStyle = '#2b1b0e'; x.fillRect(0, 0, W, 4); x.fillRect(0, H - 4, W, 4); x.fillRect(0, 0, 4, H); x.fillRect(W - 4, 0, 4, H);
}
function renglones(x, t, ancho, max = 2) {
  const pal = String(t).split(/\s+/), r = []; let l = '';
  for (const p of pal) { const n = l ? l + ' ' + p : p; if (x.measureText(n).width <= ancho || !l) l = n; else { r.push(l); l = p; } }
  if (l) r.push(l);
  if (r.length > max) { r.length = max; r[max - 1] += '…'; }
  return r.map(s => { while (x.measureText(s).width > ancho && s.length > 2) s = s.slice(0, -2) + '…'; return s; });
}
export function cartel(THREE, o = {}) {
  const cv = document.createElement('canvas'); cv.width = W; cv.height = H; const x = cv.getContext('2d');
  const tex = new THREE.CanvasTexture(cv); tex.magFilter = tex.minFilter = THREE.NearestFilter; tex.generateMipmaps = false; tex.colorSpace = THREE.SRGBColorSpace;
  const geo = new THREE.PlaneGeometry(o.ancho ?? 1.1, o.alto ?? .34), mat = new THREE.MeshBasicMaterial({map: tex, toneMapped: false});
  const m = new THREE.Mesh(geo, mat); let ultimo = null;
  const dibujar = (titulo, sub, punto) => {
    vetas(x); x.textBaseline = 'middle'; x.textAlign = 'center'; x.font = '600 31px "Pixelify Sans", monospace';
    const pt = punto ? 16 : 0, r = renglones(x, titulo, W - 20 - pt, sub ? 1 : 2), alto = 31, y0 = H / 2 + 2 - (r.length - 1) * alto / 2 - (sub ? 9 : 0);
    r.forEach((s, i) => { const cx = W / 2 + pt / 2, y = y0 + i * alto; x.fillStyle = '#3f2a14'; x.fillText(s, cx + 2, y + 2); x.fillStyle = '#fff'; x.fillText(s, cx, y);
      if (punto && !i) { const w = x.measureText(s).width; x.fillStyle = '#1a1a1a'; x.fillRect(cx - w / 2 - 16, y - 5, 10, 10); x.fillStyle = punto; x.fillRect(cx - w / 2 - 15, y - 4, 8, 8); } });
    if (sub) { x.font = '500 19px "Pixelify Sans", monospace'; const ys = y0 + r.length * alto - 2; x.fillStyle = '#2b1b0e'; x.fillText(sub, W / 2 + 1, ys + 1); x.fillStyle = '#f3e2bd'; x.fillText(sub, W / 2, ys); }   // con subtítulo el nombre va en un renglón: el subtítulo tiene que leerse
    tex.needsUpdate = true;
  };
  m.userData.poner = (titulo, sub, punto) => { ultimo = [titulo, sub, punto]; dibujar(titulo, sub, punto); };
  m.userData.soltar = () => { tex.dispose(); mat.dispose(); geo.dispose(); };
  document.fonts?.load('600 31px "Pixelify Sans"').then(() => ultimo && dibujar(...ultimo)).catch(() => {});
  return m;
}
