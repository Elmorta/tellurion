// Tellurions configurables: superficie, forma, color, tamaño, anillos, lunas, nubes, atmósfera, metal, engranajes y pedestal.
// Todo se arma acá con cajas pixeladas, como el de la referencia: caja de madera con engranajes, columna de metal,
// sol de bloque arriba, brazo horizontal con un poste y el planeta (completo, con su bioma alrededor) sobre un eje inclinado;
// las lunas van en brazos chicos que salen del poste.
import * as THREE from 'three';
import {mergeGeometries} from 'three/addons/utils/BufferGeometryUtils.js';

import {OPCIONES, TINTES, COLORES_ANILLO, diseño} from './opciones.js';
export {OPCIONES, TINTES, COLORES_ANILLO, diseño};

// paleta de cada bioma: [principales, de acento (manchas grandes), salpicado]
const BIOMA = {
  pasto: [[[92, 158, 56], [80, 142, 48], [106, 170, 64]], [[52, 96, 200], [60, 110, 214]], [[122, 86, 56]]],
  nieve: [[[236, 242, 250], [222, 232, 244], [246, 250, 255]], [[150, 196, 240], [170, 210, 248]], [[52, 92, 60]]],
  nether: [[[112, 40, 40], [128, 48, 44], [96, 34, 36]], [[255, 130, 24], [240, 100, 20]], [[84, 64, 50]]],
  amatista: [[[136, 86, 200], [118, 72, 180], [150, 100, 214]], [[226, 180, 250], [200, 150, 240]], [[226, 226, 230]]],
  desierto: [[[226, 206, 140], [216, 194, 128], [236, 216, 152]], [[206, 176, 110], [196, 164, 100]], [[70, 130, 50]]],
  oceano: [[[44, 92, 200], [38, 82, 186], [52, 104, 214]], [[92, 158, 56], [226, 206, 140]], [[150, 190, 230]]],
  end: [[[222, 222, 160], [210, 210, 148], [232, 232, 172]], [[28, 18, 40], [46, 28, 66]], [[170, 120, 170]]],
};
const METAL = {laton: [[196, 144, 54], [226, 176, 76]], cobre: [[176, 98, 56], [222, 140, 92]], hierro: [[136, 136, 142], [196, 196, 204]], oro: [[222, 166, 30], [255, 224, 96]]};
const PEDESTAL = {madera: [[92, 60, 34], [110, 76, 44]], piedra: [[110, 110, 110], [140, 140, 140]], obsidiana: [[28, 18, 40], [60, 30, 90]]};
const LUNA = {roca: [0x8a8a8a, 0], hielo: [0xbfe6ff, .25], lava: [0xff7a20, 1.2], oro: [0xffd24a, .3]};

const jit = (c, v) => c.map(x => Math.max(0, Math.min(255, x + Math.round((Math.random() * 2 - 1) * v))));
function texRuido(a, b, banda = 0) {
  const c = document.createElement('canvas'); c.width = c.height = 16; const x = c.getContext('2d');
  for (let i = 0; i < 16; i++) for (let j = 0; j < 16; j++) {
    const base = banda ? (j < banda + (i * 7 % 3 === 0 ? 1 : 0) ? a : b) : ((i + j) % 7 === 0 ? b : a);
    x.fillStyle = `rgb(${jit(base, 12).join(',')})`; x.fillRect(i, j, 1, 1);
  }
  const t = new THREE.CanvasTexture(c); t.magFilter = THREE.NearestFilter; t.minFilter = THREE.NearestFilter; t.colorSpace = THREE.SRGBColorSpace; return t;
}
const cache = new Map();
const memo = (k, f) => { if (!cache.has(k)) cache.set(k, f()); return cache.get(k); };

// color de bloque del bioma en (i,j,k): manchas de acento con ruido suave, salpicado con un hash, el resto en tonos principales
const hash = (i, j, k) => { const s = Math.sin(i * 127.1 + j * 311.7 + k * 74.7) * 43758.5453; return s - Math.floor(s); };
function colorBioma(sup, i, j, k) {
  const [pri, ac, sal] = BIOMA[sup] || BIOMA.pasto, h = hash(i, j, k);
  const n = (Math.sin(i * .9 + j * .4 + 1.3) + Math.sin(j * .7 - k * 1.1) + Math.sin(k * .8 + i * .5 + .7)) / 3;
  const c = n > .38 ? ac[Math.floor(h * ac.length)] : h < .06 ? sal[0] : pri[Math.floor(h * 97) % pri.length];
  return new THREE.Color().setRGB(c[0] / 255, c[1] / 255, c[2] / 255, THREE.SRGBColorSpace);
}
// esfera de voxeles (10 de diámetro): solo las caras de afuera, con el color del bioma en todas
function geoVoxel(sup, r) {
  const N = 10, R = 4.95, s = 2 * r / N, den = (i, j, k) => { const x = i + .5 - N / 2, y = j + .5 - N / 2, z = k + .5 - N / 2; return x * x + y * y + z * z <= R * R; };
  const pos = [], nor = [], col = [], idx = [];
  const CARAS = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]];
  for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) for (let k = 0; k < N; k++) {
    if (!den(i, j, k)) continue; const c = colorBioma(sup, i, j, k);
    for (const [a, b, d] of CARAS) {
      if (den(i + a, j + b, k + d)) continue;
      const cx = (i + .5 - N / 2) * s, cy = (j + .5 - N / 2) * s, cz = (k + .5 - N / 2) * s, h = s / 2, v0 = pos.length / 3;
      const eje = a ? 0 : b ? 1 : 2, u = [[0, 1, 0], [0, 0, 1], [1, 0, 0]][eje], w = [[0, 0, 1], [1, 0, 0], [0, 1, 0]][eje], sg = a + b + d;
      for (const [p, q] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
        pos.push(cx + (a * h) + (u[0] * p + w[0] * q) * h, cy + (b * h) + (u[1] * p + w[1] * q) * h, cz + (d * h) + (u[2] * p + w[2] * q) * h);
        nor.push(a, b, d); col.push(c.r, c.g, c.b);
      }
      if (sg > 0) idx.push(v0, v0 + 1, v0 + 2, v0, v0 + 2, v0 + 3); else idx.push(v0, v0 + 2, v0 + 1, v0, v0 + 3, v0 + 2);
    }
  }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); g.setIndex(idx); g.computeBoundingSphere(); return g;
}

export function fabrica({matLuna, colorDeNombre, apagar}) {
  const r0 = .3;                            // radio del planeta a tamaño 1 (la caja mide .78: se ve el mecanismo)
  const ALTO_BRAZO = 1.0, LARGO = .88, ALTO_SOL = 1.22, POSTE = .14;
  const matMetal = k => memo('metal' + k, () => new THREE.MeshStandardMaterial({map: texRuido(...METAL[k]), metalness: .85, roughness: .35}));
  const matMadera = memo('madera', () => new THREE.MeshStandardMaterial({map: texRuido([92, 60, 34], [74, 48, 26], 0), roughness: .9}));
  const matVox = memo('voxel', () => new THREE.MeshStandardMaterial({vertexColors: true, roughness: .85}));
  const matSol = e => memo('sol' + e, () => e === 'prendido' ? new THREE.MeshStandardMaterial({map: texRuido([255, 214, 70], [255, 236, 130]), emissive: 0xffc02a, emissiveIntensity: .9, roughness: .5})
    : e === 'apagado' ? new THREE.MeshStandardMaterial({map: texRuido([96, 88, 74], [80, 74, 62]), roughness: .8})
    : new THREE.MeshStandardMaterial({map: texRuido([206, 170, 70], [184, 150, 60]), emissive: 0xffb020, emissiveIntensity: .25, roughness: .6}));
  const geoCaja = memo('geoLuna', () => new THREE.BoxGeometry(1, 1, 1));
  const caja = (mat, sx, sy, sz, x, y, z) => { const m = new THREE.Mesh(geoCaja, mat); m.scale.set(sx, sy, sz); m.position.set(x, y, z); return m; };
  const fundir = cajas => mergeGeometries(cajas.map(([sx, sy, sz, x, y, z]) => geoCaja.clone().applyMatrix4(new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), new THREE.Quaternion(), new THREE.Vector3(sx, sy, sz)))));
  function tenir(o, tinte) {
    if (!tinte) return; const c = new THREE.Color(tinte);
    const t1 = mt => memo(mt.uuid + tinte, () => { const n = mt.clone(); n.color.multiply(c); return n; });
    o.traverse(x => { if (x.isMesh) x.material = Array.isArray(x.material) ? x.material.map(t1) : t1(x.material); });
  }
  function engranaje(r, metal) {   // engranaje de cajas en el plano XY: plato y 8 dientes en una sola geometría
    const geo = memo('engr' + r, () => {
      const o = new THREE.Object3D(), partes = [];
      const c = (sx, sy, x, y, rz) => { o.position.set(x, y, 0); o.rotation.set(0, 0, rz); o.scale.set(sx, sy, .05); o.updateMatrix(); partes.push(geoCaja.clone().applyMatrix4(o.matrix)); };
      c(r * 1.3, r * 1.3, 0, 0, 0);
      for (let k = 0; k < 8; k++) { const a = k * Math.PI / 4; c(r * .34, r * .34, Math.cos(a) * r * .85, Math.sin(a) * r * .85, a); }
      return mergeGeometries(partes);
    });
    const g = new THREE.Group(); g.add(new THREE.Mesh(geo, matMetal(metal)));
    return g;
  }
  function planeta(d) {   // el cuerpo del planeta centrado en el origen, con nubes, atmósfera y anillos
    const g = new THREE.Group(), k = r0 / .47;
    let cuerpo;
    if (d.forma === 'cubo') {
      const t = memo('cubo' + d.sup, () => { const [pri, ac] = BIOMA[d.sup] || BIOMA.pasto; return new THREE.MeshStandardMaterial({map: texRuido(pri[0], ac[0]), roughness: .85}); });
      cuerpo = new THREE.Mesh(memo('geoCubo', () => new THREE.BoxGeometry(r0 * 1.6, r0 * 1.6, r0 * 1.6)), t);
    } else if (d.forma === 'facetado') {
      const geo = memo('faceta' + d.sup, () => {
        const g2 = new THREE.IcosahedronGeometry(r0 * 1.02, 1).toNonIndexed(), p = g2.attributes.position, col = [];
        for (let f = 0; f < p.count / 3; f++) { const c = colorBioma(d.sup, Math.round(p.getX(f * 3) * 30), Math.round(p.getY(f * 3) * 30), Math.round(p.getZ(f * 3) * 30)); for (let q = 0; q < 3; q++) col.push(c.r, c.g, c.b); }
        g2.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); return g2;
      });
      cuerpo = new THREE.Mesh(geo, memo('facetado', () => new THREE.MeshStandardMaterial({vertexColors: true, flatShading: true, roughness: .8})));
    } else cuerpo = new THREE.Mesh(memo('vox' + d.sup, () => geoVoxel(d.sup, r0)), matVox);
    tenir(cuerpo, d.tinte); g.add(cuerpo);
    if (d.nubes === 'si') {
      const n = 46, im = new THREE.InstancedMesh(geoCaja, memo('nube', () => new THREE.MeshStandardMaterial({color: 0xffffff, roughness: 1, transparent: true, opacity: .9})), n), o = new THREE.Object3D();
      for (let i = 0; i < n; i++) {
        const grupo = Math.floor(i / 6), th = grupo * 2.4 + (i % 6) * .14, ph = .9 + Math.sin(grupo * 1.7) * .6 + (i % 3) * .1;
        o.position.setFromSphericalCoords(r0 * 1.14, ph, th); o.scale.set(.1 * k, .045 * k, .1 * k); o.lookAt(0, 0, 0); o.updateMatrix(); im.setMatrixAt(i, o.matrix);
      }
      g.add(im); g.userData.nubes = im;
    }
    if (d.atm) g.add(new THREE.Mesh(memo('geoAtm' + r0, () => new THREE.SphereGeometry(r0 * 1.24, 18, 12)),
      memo('atm' + d.atm, () => new THREE.MeshBasicMaterial({color: d.atm, transparent: true, opacity: .11, blending: THREE.AdditiveBlending, depthWrite: false}))));
    if (d.anillos !== '0') {   // en el plano del ecuador: el eje inclinado ya los inclina
      const filas = d.anillos === '2' ? 3 : 1, por = 56, im = new THREE.InstancedMesh(geoCaja, memo('anillo' + d.colAnillo, () => new THREE.MeshStandardMaterial({color: d.colAnillo, metalness: .3, roughness: .6})), filas * por), o = new THREE.Object3D();
      let i = 0; for (let f = 0; f < filas; f++) for (let q = 0; q < por; q++) {
        const a = q / por * Math.PI * 2, r = r0 * (1.55 + f * .17); o.position.set(Math.cos(a) * r, 0, Math.sin(a) * r); o.rotation.set(0, -a, 0); o.scale.set(.06 * k, .025 * k, .11 * k); o.updateMatrix(); im.setMatrixAt(i++, o.matrix);
      }
      g.add(im);
    }
    return g;
  }
  // un brazo chico que sale del poste del planeta y lleva una luna en la punta; gira solo alrededor del planeta
  function brazoLuna(centro, r, alto, mat, tam, metal) {
    const b = new THREE.Group(); b.position.copy(centro);   // las dos varillas en una sola geometría
    b.add(new THREE.Mesh(memo(`bl${r.toFixed(3)}_${alto.toFixed(3)}`, () => fundir([[r, .018, .018, r / 2, alto, 0], [.018, Math.abs(alto) + .02, .018, 0, alto / 2, 0]])), matMetal(metal)));
    const l = caja(mat, tam, tam, tam, r, alto, 0); b.add(l); return b;
  }
  function crearTellurion(m, {fijos = false} = {}) {   // fijos: engranajes de la caja quietos (estantería: van instanciados)
    const d = diseño(m), g = new THREE.Group(), est = m.estado === 'prendido' ? 'prendido' : m.estado === 'apagado' ? 'apagado' : 'dormido';
    const ph = d.pedestal === 'ninguno' ? 0 : .3, cuerpo = new THREE.Group(); cuerpo.position.y = ph; g.add(cuerpo);
    if (ph) g.add(caja(memo('ped' + d.pedestal, () => new THREE.MeshStandardMaterial({map: texRuido(...PEDESTAL[d.pedestal]), roughness: .9})), 1.02, ph, 1.02, 0, ph / 2, 0));
    const met = matMetal(d.metal), extras = [];
    // caja de madera con filos de metal, y engranajes a la vista en el frente y el costado
    cuerpo.add(caja(matMadera, .78, .32, .78, 0, .19, 0), caja(met, .86, .05, .86, 0, .025, 0), caja(met, .86, .06, .86, 0, .38, 0));
    for (const [x, z, ry, r, v] of [[-.15, .395, 0, .11, 1.1], [.14, .395, 0, .08, -1.6], [.395, .08, Math.PI / 2, .1, -1.2]]) {
      const e = engranaje(r, d.metal), soporte = new THREE.Group(); soporte.position.set(x, .2, z); soporte.rotation.y = ry; soporte.add(e); cuerpo.add(soporte); if (!fijos) extras.push({o: e, v, eje: 'z'});
    }
    for (let q = 0; q < +d.engr; q++) {   // engranajes extra arriba de la caja, acostados alrededor de la columna
      const a = [Math.PI * .25, Math.PI * 1.25, Math.PI * .75][q], e = engranaje([.12, .1, .08][q], d.metal), s = new THREE.Group();
      s.position.set(Math.cos(a) * .27, .42, Math.sin(a) * .27); s.rotation.x = -Math.PI / 2; s.add(e); cuerpo.add(s); extras.push({o: e, v: (q % 2 ? -1 : 1) * 1.4, eje: 'z'});
    }
    // columna y sol de bloque arriba
    cuerpo.add(caja(met, .1, ALTO_SOL - .4, .1, 0, (ALTO_SOL + .4) / 2 - .08, 0), caja(matSol(est), .26, .26, .26, 0, ALTO_SOL, 0));
    // lo que gira alrededor de la columna: el engranaje central, el brazo con su contrapeso y el planeta
    const orb = new THREE.Group(); orb.rotation.y = Math.random() * 6.28; cuerpo.add(orb);
    // engranaje central, brazo, contrapeso y poste giran juntos: una sola geometría
    orb.add(new THREE.Mesh(memo('orbe', () => {
      const cubo = engranaje(.16, 'laton').children[0].geometry.clone().applyMatrix4(new THREE.Matrix4().makeRotationX(-Math.PI / 2)).translate(0, ALTO_BRAZO - .04, 0);
      return mergeGeometries([cubo, fundir([[LARGO, .07, .08, LARGO / 2, ALTO_BRAZO, 0], [.34, .07, .08, -.17, ALTO_BRAZO, 0], [.13, .13, .13, -.36, ALTO_BRAZO, 0], [.06, POSTE + .02, .06, LARGO, ALTO_BRAZO + POSTE / 2, 0]])]);
    }), met));
    const tam = +d.tam || 1, rp = r0 * tam;
    const centro = new THREE.Vector3(LARGO, ALTO_BRAZO + POSTE + rp + .02, 0);
    const eje = new THREE.Group(); eje.position.copy(centro); eje.rotation.z = .41; orb.add(eje);
    eje.add(caja(met, .025, rp * 2 + .26, .025, 0, 0, 0));   // el eje inclinado que atraviesa el planeta
    const pl = new THREE.Group(), cuerpoPl = planeta(d); cuerpoPl.scale.setScalar(tam); pl.add(cuerpoPl); eje.add(pl);
    if (est === 'apagado') apagar(pl);
    if (cuerpoPl.userData.nubes) extras.push({o: cuerpoPl.userData.nubes, v: .25, eje: 'y'});
    for (let q = 0; q < +d.lunas; q++) {   // lunas del diseño, cada una en su brazo
      const [c, e] = LUNA[d.tipoLuna], b = brazoLuna(new THREE.Vector3(LARGO, ALTO_BRAZO + POSTE * .5, 0), rp + .2 + q * .12, rp * .4 + q * .06 - .02,
        memo('luna' + d.tipoLuna, () => new THREE.MeshStandardMaterial({color: c, emissive: c, emissiveIntensity: e, roughness: .7})), .1 - q * .015, d.metal);
      b.rotation.y = q * 2.1 + .5; orb.add(b); extras.push({o: b, v: .9 - q * .2, eje: 'y'});
    }
    (m.amigos || []).slice(0, 4).forEach((n, i) => {   // las lunitas brillantes son los amigos conectados
      const b = brazoLuna(new THREE.Vector3(LARGO, ALTO_BRAZO + POSTE * .5, 0), rp + .14 + i * .08, -.06 - i * .03, matLuna(colorDeNombre(n)), .075, d.metal);
      b.rotation.y = i * 1.6; orb.add(b); extras.push({o: b, v: 1.5 - i * .2, eje: 'y'});
    });
    if (est === 'apagado') for (const e of extras) e.v = 0;   // apagado: el mecanismo quieto
    g.userData = {orb, pl, lunas: [], extras, vel: est === 'prendido' ? .4 : est === 'apagado' ? 0 : .12, alto: ph, centro};
    return g;
  }
  return {crearTellurion, r0, sol: new THREE.Vector3(0, ALTO_SOL, 0)};
}
