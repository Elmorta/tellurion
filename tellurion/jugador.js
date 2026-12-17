// El jugador del taller: el modelo de skinview3d (MIT, PlayerObject) con la skin de la cuenta o una de fábrica del jar.
// Detecta 64x32 viejas y brazos finos con skinview-utils (MIT). Pies en y=0, la escena lo escala a 1,8 bloques.
import * as THREE from 'three';
import {PlayerObject, IdleAnimation} from 'skinview3d';
import {loadSkinToCanvas, inferModelType} from 'skinview-utils';
export {skinDeFabrica} from './skin.js';

export function crearJugador() {
  const raiz = new THREE.Group(), p = new PlayerObject();
  p.remove(p.cape, p.elytra); if (p.ears) p.remove(p.ears);   // sin capa, élitros ni orejas: no se cuentan en el tamaño
  const cv = document.createElement('canvas'); cv.width = cv.height = 64;
  const tex = new THREE.CanvasTexture(cv); tex.magFilter = THREE.NearestFilter; tex.minFilter = THREE.NearestFilter; tex.colorSpace = THREE.SRGBColorSpace;
  p.skin.map = tex; raiz.add(p);
  p.updateMatrixWorld(true); { const b = new THREE.Box3().setFromObject(p); p.position.y = -b.min.y; }
  raiz.traverse(o => { if (o.isMesh) o.castShadow = false; });
  const quieto0 = new IdleAnimation(); let antes = 0;
  raiz.userData = {
    partes: p.skin,
    ponerSkin(img) { loadSkinToCanvas(cv, img); p.skin.modelType = inferModelType(cv); tex.needsUpdate = true; },
    animar(t, quieto) { const dt = antes ? Math.min(.1, t - antes) : 0; antes = t; if (!quieto) quieto0.update(p, dt); },
  };
  return raiz;
}
