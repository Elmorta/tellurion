// Opciones del diseñador de planetarios: tablas sin 3D (las usa también el modo liviano).
export const OPCIONES = {
  sup: [['pasto', 'Pasto'], ['nieve', 'Nieve'], ['nether', 'Lava'], ['amatista', 'Amatista'], ['desierto', 'Desierto'], ['oceano', 'Océano'], ['end', 'End'], ['mesa', 'Badlands'], ['cerezo', 'Cerezo'], ['hongos', 'Hongos'], ['sculk', 'Sculk']],
  bloque: [['', 'Del bioma'], ['diamond_block', 'Diamante'], ['emerald_block', 'Esmeralda'], ['gold_block', 'Oro'], ['copper_block', 'Cobre'], ['prismarine', 'Prismarina'], ['glowstone', 'Piedra luminosa'], ['obsidian', 'Obsidiana'], ['quartz_block', 'Cuarzo'], ['honeycomb_block', 'Panal']],
  forma: [['esfera', 'Esfera'], ['cubo', 'Cubo'], ['facetado', 'Facetado'], ['achatado', 'Achatado'], ['dona', 'Dona']],
  tamPl: [['2.4', 'Chico'], ['3.3', 'Mediano'], ['4.2', 'Grande']],
  tinte: [['', 'Sin'], ['#ff9a7a', 'Coral'], ['#ffd166', 'Ámbar'], ['#9be27a', 'Verde'], ['#7ad3ff', 'Celeste'], ['#b69cff', 'Lila'], ['#ff8fc8', 'Rosa']],
  anillos: [['0', 'Sin'], ['1', 'Finos'], ['2', 'Anchos'], ['3', 'Dobles']],
  matAnillo: [['smooth_quartz', 'Cuarzo'], ['gold_block', 'Oro'], ['copper_block', 'Cobre'], ['amethyst_block', 'Amatista'], ['prismarine_bricks', 'Prismarina'], ['packed_ice', 'Hielo']],
  lunas: [['0', '0'], ['1', '1'], ['2', '2'], ['3', '3'], ['4', '4'], ['5', '5']],
  tipoLuna: [['roca', 'Roca'], ['hielo', 'Hielo'], ['lava', 'Lava'], ['oro', 'Oro'], ['calabaza', 'Calabaza'], ['esmeralda', 'Esmeralda']],
  nubes: [['no', 'Sin'], ['si', 'Con']],
  atm: [['', 'Sin'], ['#6fb6ff', 'Azul'], ['#ff8fc8', 'Rosa'], ['#8dff9a', 'Verde'], ['#ffd27a', 'Dorada']],
  brazos: [['1', '1'], ['2', '2'], ['3', '3'], ['4', '4']],
  largo: [['4', 'Corto'], ['6', 'Mediano'], ['8', 'Largo']],
  metal: [['laton', 'Latón'], ['cobre', 'Cobre'], ['hierro', 'Hierro'], ['oro', 'Oro']],
  engr: [['0', '0'], ['1', '1'], ['2', '2'], ['3', '3'], ['4', '4'], ['5', '5'], ['6', '6']],
  dientes: [['chicos', 'Chicos'], ['mixtos', 'Mixtos'], ['grandes', 'Grandes']],
  formaBase: [['cuadrada', 'Cuadrada'], ['redonda', 'Redonda'], ['escalonada', 'Escalonada']],
  pedestal: [['ninguno', 'Ninguno'], ['madera', 'Madera'], ['piedra', 'Piedra'], ['obsidiana', 'Obsidiana'], ['cuarzo', 'Cuarzo']],
};
// nombres para los paneles, en el orden en que se muestran (planeta, satélites, mecanismo, base)
export const NOMBRES = {sup: 'Superficie', bloque: 'Bloque del planeta', forma: 'Forma', tamPl: 'Tamaño', tinte: 'Color', anillos: 'Anillos', matAnillo: 'Material del anillo',
  lunas: 'Lunas', tipoLuna: 'Tipo de luna', nubes: 'Nubes', atm: 'Atmósfera', brazos: 'Brazos', largo: 'Largo del brazo', metal: 'Metal', engr: 'Engranajes', dientes: 'Dientes',
  formaBase: 'Base', pedestal: 'Pedestal'};
export const TINTES = ['', '#ff9a7a', '#ffd166', '#9be27a', '#7ad3ff', '#b69cff', '#ff8fc8', '#e8e8e8'];
export const COLORES_ANILLO = ['#d8c890', '#c9a23a', '#9fd3ff', '#e9a0ff', '#ff9a5a', '#e8e8e8'];
// valores de cualquier diseño viejo o raro se corrigen acá: nunca llega al 3D algo que no esté en las tablas
export function diseño(m) {
  const d = Object.assign({sup: m.planeta || 'pasto', bloque: '', forma: 'esfera', tamPl: '3.3', tinte: '', anillos: '0', matAnillo: 'smooth_quartz', colAnillo: COLORES_ANILLO[0], lunas: '0', tipoLuna: 'roca',
    nubes: 'no', atm: '', brazos: '1', largo: '6', metal: 'laton', engr: '0', dientes: 'mixtos', formaBase: 'cuadrada', pedestal: 'ninguno'}, m.diseño || {});
  for (const k of Object.keys(OPCIONES)) if (!OPCIONES[k].some(([v]) => String(v) === String(d[k]))) d[k] = k === 'sup' && OPCIONES.sup.some(([v]) => v === m.planeta) ? m.planeta : OPCIONES[k][k === 'tamPl' || k === 'largo' ? 1 : 0][0];
  return d;
}
