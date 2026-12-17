/* ---------- arranque ---------- */
(async()=>{
  try{const k=await TH.invoke('compu');REAL.ram=k.ramGB||8;DEV.ram=REAL.ram}catch(e){}
  try{const a=await TH.invoke('ajustes');REAL.version=a.version||'';const aj=a.ajustes||{};if(aj.avisos===false)REAL.avisos=false;if(aj.esconder===false)REAL.esconder=false}catch(e){}
  await leerCuentas();
  let e=await TH.invoke('estado');
  if(!e.casas.length){const imp=await TH.invoke('importar_viejos');if(imp.length){e=await TH.invoke('estado');toast(`Traje ${imp.length>1?imp.length+' servidores':'tu servidor'} del launcher viejo. La carpeta del juego es la misma: no abras los dos launchers a la vez.`,7000)}}
  REAL.jugador=e.jugador||'';
  // las casas de prueba del taller no van al bosque
  const casas=e.casas.filter(c=>!prefDe(c,'prueba',false));
  // si hay más casas que árboles, la próxima vez el bosque crece
  if(casas.length>TREES.length)pedirArboles(casas.length);
  const usados=new Set();
  for(const c of casas){if(c.arbol>=0&&c.arbol<TREES.length&&!usados.has(c.arbol))usados.add(c.arbol);else c.arbol=-1}
  for(const c of casas){if(c.arbol<0){const f=ORDEN.find(i=>i<TREES.length&&!usados.has(i));if(f==null){REAL.sobran.push(c);continue}c.arbol=f;usados.add(f);TH.invoke('casa_arbol',{id:c.id,arbol:f}).catch(()=>{})}
    const h=houses[c.arbol];h.casa=c;h.callado=false;h.build(infoDe(c),true);mundoCartel(h)}
  // arrancás parado frente a la casa donde jugaste la última vez
  {const u=casas.filter(c=>c.arbol>=0&&+prefDe(c,'ultima',0)>0).sort((a,b)=>prefDe(b,'ultima',0)-prefDe(a,'ultima',0))[0];if(u)focusTree(u.arbol)}
  pintarSobran();
  await skinGuardada();
  if(!REAL.jugador&&!(REAL.cuentas&&REAL.cuentas.cuentas.length))pedirNombre();else if(!casas.length)forestTip();
  pingTodas();setInterval(pingTodas,120000);
  // un link treehouse:// con el que se abrió Treehouse
  try{const u=await TH.invoke('enlace_pendiente');if(u)abrirEnlace(u)}catch(e){}
  THEV.listen('enlace',()=>TH.invoke('enlace_pendiente').then(u=>{if(u)abrirEnlace(u)}).catch(()=>{}));
  // lo que va en el fondo: versiones de Minecraft, las casas que se actualizan solas, Treehouse nuevo
  TH.invoke('versiones_minecraft').then(v=>{if(Array.isArray(v)&&v.length){MCV.Vanilla.splice(0,MCV.Vanilla.length,...v);MC_LAST=MCV.Vanilla[0]}}).catch(()=>{});
  TH.invoke('ajustes').then(a=>{REAL.ver=a.version}).catch(()=>{});novedadesVersion();setTimeout(()=>{autoActualizar();avisoVersion()},8000);setTimeout(avisoEspacio,40000)})().catch(err=>toast('No pude leer tus casas: '+err,8000));
