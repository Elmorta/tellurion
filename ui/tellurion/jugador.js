// El jugador del taller: modelo de bloques con proporciones de Minecraft que usa una skin de 64x64 (o 64x32 vieja).
// La skin de fábrica es propia (relojero con antiparras y delantal), pintada acá en un canvas.
import * as THREE from 'three';

const P = 1 / 16;   // 1 pixel de skin = 1/16 de bloque
import {SKINS, pintarSkin} from './skin.js';
export {SKINS, pintarSkin};

// UV de una caja de skin: origen (u,v), tamaño (w,h,d) en pixeles; caras de BoxGeometry: +x,-x,+y,-y,+z,-z
function cajaSkin(w, h, d, u, v, tex, infla = 0, transp = false) {
  const g = new THREE.BoxGeometry((w + infla) * P, (h + infla) * P, (d + infla) * P), uv = g.attributes.uv;
  const rects = [[u + d + w, v + d, d, h], [u, v + d, d, h], [u + d, v, w, d], [u + d + w, v, w, d], [u + d, v + d, w, h], [u + 2 * d + w, v + d, w, h]];
  rects.forEach(([x, y, rw, rh], f) => {
    const W = tex.w, H = tex.h, x0 = x / W, x1 = (x + rw) / W, y0 = 1 - y / H, y1 = 1 - (y + rh) / H;
    uv.setXY(f * 4, x0, y0); uv.setXY(f * 4 + 1, x1, y0); uv.setXY(f * 4 + 2, x0, y1); uv.setXY(f * 4 + 3, x1, y1);
  });
  return new THREE.Mesh(g, transp ? tex.matTransp : tex.mat);
}

export function crearJugador() {
  const raiz = new THREE.Group(), tex = {w: 64, h: 64};
  const t = new THREE.CanvasTexture(pintarSkin(0)); t.magFilter = THREE.NearestFilter; t.minFilter = THREE.NearestFilter; t.colorSpace = THREE.SRGBColorSpace;
  tex.mat = new THREE.MeshStandardMaterial({map: t, roughness: .85, alphaTest: .5});
  tex.matTransp = new THREE.MeshStandardMaterial({map: t, roughness: .85, transparent: true, alphaTest: .1, side: THREE.DoubleSide});
  const partes = {};
  function armar(slim) {
    raiz.clear(); const aw = slim ? 3 : 4, nueva = tex.h === 64;
    const pierna = (u, v) => { const p = new THREE.Group(); const m = cajaSkin(4, 12, 4, u, v, tex); m.position.y = -6 * P; p.add(m); return p; };
    const brazo = (u, v) => { const p = new THREE.Group(); const m = cajaSkin(aw, 12, 4, u, v, tex); m.position.y = -5 * P; p.add(m); return p; };
    partes.pd = pierna(0, 16); partes.pd.position.set(-2 * P, 12 * P, 0);
    partes.pi = pierna(nueva ? 16 : 0, nueva ? 48 : 16); partes.pi.position.set(2 * P, 12 * P, 0);
    if (!nueva) partes.pi.scale.x = -1;
    const torso = cajaSkin(8, 12, 4, 16, 16, tex); torso.position.y = 18 * P;
    partes.bd = brazo(40, 16); partes.bd.position.set(-(4 + aw / 2) * P, 22 * P, 0);
    partes.bi = brazo(nueva ? 32 : 40, nueva ? 48 : 16); partes.bi.position.set((4 + aw / 2) * P, 22 * P, 0);
    if (!nueva) partes.bi.scale.x = -1;
    partes.cab = new THREE.Group(); partes.cab.position.y = 24 * P;
    const cab = cajaSkin(8, 8, 8, 0, 0, tex), som = cajaSkin(8, 8, 8, 32, 0, tex, 1, true);
    cab.position.y = som.position.y = 4 * P; partes.cab.add(cab, som);
    raiz.add(partes.pd, partes.pi, torso, partes.bd, partes.bi, partes.cab);
    raiz.traverse(o => { if (o.isMesh) o.castShadow = false; });
  }
  armar(false);
  raiz.userData = {
    partes,
    // skin desde una imagen (dataURL o canvas); detecta 64x32 y brazos finos (pixel transparente en 54,20)
    ponerSkin(img) {
      const c = document.createElement('canvas'); c.width = img.width; c.height = img.height; const x = c.getContext('2d'); x.drawImage(img, 0, 0);
      tex.w = 64; tex.h = img.height >= 64 ? 64 : 32;
      const slim = tex.h === 64 && x.getImageData(54, 20, 1, 1).data[3] === 0;
      t.image = c; t.needsUpdate = true; armar(slim);
    },
    animar(tiempo, quieto) {
      const s = quieto ? 0 : Math.sin(tiempo * 1.3) * .05;
      partes.bd.rotation.x = s; partes.bi.rotation.x = -s; partes.cab.rotation.y = quieto ? 0 : Math.sin(tiempo * .4) * .25;
    },
  };
  return raiz;
}
