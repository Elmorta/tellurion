/* ---------- Treehouse de verdad ----------
   herramientas/armar-ui.py mete este archivo al final del código del prototipo, así puede
   reemplazar sus funciones (construir, abrir la casa, jugar, el personaje) por las que hablan con
   el launcher (src-tauri) y con la lógica del launcher viejo (motor/casa.ps1).
   Lo que todavía no existe de verdad queda afuera o avisa que es de muestra. */
const TH=window.__TAURI__.core,THEV=window.__TAURI__.event;
const REAL={jugador:'',ram:8,consulta:null,obra:null,tallerAvisado:false};
const RUN={};
const CARG={neoforge:'NeoForge',forge:'Forge',fabric:'Fabric',quilt:'Quilt',vanilla:'Vanilla'};
const verTxt=c=>{if(!c.minecraft)return c.instalada?'':'se instala al jugar';const g=CARG[String(c.cargador).toLowerCase()]||c.cargador||'';return (g?g+' ':'')+c.minecraft+(c.instalada?'':' · se instala al jugar')};
const nombreDe=c=>String(c.nombre||'Casa nueva').replace(/_/g,' ');
const infoDe=c=>{const i={kind:c.tipo==='mundo'?'solo':c.tipo==='pack'?'pack':'server',name:nombreDe(c),online:false,ver:verTxt(c),faces:[],day:1,last:'todavía sin jugar'};
  if(c.tipo==='pack')i.linea=`${verTxt(c)}${c.mods?` · ${c.mods} mods`:''}`;return i};
// la línea del cartel de las casas de mundo: Día N · jugaste ayer
async function mundoCartel(h){const c=h.casa;if(!c||c.tipo!=='mundo')return;let m;try{m=await TH.invoke('casa_mundo_info',{id:c.id})}catch(e){return}
  if(h.casa!==c)return;if(m&&m.dia){h.day=m.dia;h.last=jugaste(m.ultima)}else{h.day=1;h.last='todavía sin jugar'}if(h.state==='built')refreshSign(h)}
const mb=b=>(b/1048576).toFixed(b>104857600?0:1).replace('.',',')+' MB';
const okNombre=s=>/^[A-Za-z0-9_]{3,16}$/.test(s);
const casaDe=id=>houses.find(h=>h.casa&&h.casa.id===id);

// lo de muestra del prototipo se va
emptyForest(false);upd.remove();
friendJoin=()=>false;
meTip.innerHTML='<div class="t">ese sos vos<small>tocá para cambiar tu nombre</small></div>';
{const st=document.createElement('style');st.textContent=`
.th-bar{height:14px;background:var(--slot);border:3px solid var(--wood-edge);margin-top:12px}
.th-bar i{display:block;height:100%;background:var(--lamp);transition:width .3s}
.th-log{margin-top:10px}.th-log p{margin:4px 0;font-size:13.5px;line-height:1.4;color:var(--on-wood-soft)}
.th-log .ok{color:var(--on-wood)}.th-log .aviso{color:var(--lamp-hi)}.th-log .falla{color:#ffb9a8}
.th-caida{margin-top:10px;padding:10px 12px;background:rgba(20,12,6,.35);color:var(--on-wood);border:3px solid var(--wood-edge);border-left-width:8px;line-height:1.45}.th-caida p{margin:0 0 6px}.th-caida .row{display:flex;flex-wrap:wrap;gap:6px;margin-top:8px}
.th-sale{margin-top:12px;padding:10px 12px;background:rgba(20,12,6,.35);border:3px solid var(--wood-edge);color:var(--on-wood);line-height:1.45}
#thSalir{position:fixed;z-index:8;top:calc(12px + env(safe-area-inset-top,0px));right:max(16px,env(safe-area-inset-right,0px));font-family:var(--f-hand);font-size:20px;line-height:1;color:var(--paper);background:none;border:0;padding:4px 2px;cursor:pointer;text-shadow:0 2px 0 rgba(20,12,6,.75)}
#thSalir:hover,#thSalir:focus-visible{color:var(--lamp-hi)}
.th-reg{margin-top:8px;height:38vh;min-height:140px;overflow:auto;background:rgba(10,6,3,.6);border:3px solid var(--wood-edge);padding:8px 10px;font:11.5px/1.45 ui-monospace,Consolas,monospace;color:#d9cdb8;white-space:pre-wrap;word-break:break-word;-webkit-user-select:text;user-select:text;cursor:text}
.th-reg .w{color:#f2c46b}.th-reg .e{color:#ffb9a8}.th-reg .v{color:var(--on-wood-soft);font-style:italic}
.th-regbar{display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin-top:12px}
.th-muestra{position:fixed;z-index:15;left:50%;translate:-50% 0;bottom:calc(18px + env(safe-area-inset-bottom,0px));padding:8px 14px;max-width:calc(100vw - 32px);box-sizing:border-box;font-size:14px;color:var(--on-wood);text-align:center}
`;document.head.appendChild(st)}

/* ---------- el motor (la lógica del launcher viejo) ---------- */
// cuánto se jugó, dicho en criollo
const durTxt=s=>{s=Math.round(+s||0);if(s<60)return 'menos de un minuto';const m=Math.round(s/60);if(m<60)return m+' min';const h=Math.floor(m/60),r=m%60;return h+' h'+(r?' '+r+' min':'')};
function anotarJugado(h,r,seg){r.seg=(r.seg||0)+seg;const c=h&&h.casa;if(!c)return;if(!c.prefs||typeof c.prefs!=='object')c.prefs={};
  c.prefs.jugado=(+c.prefs.jugado||0)+seg;c.prefs.veces=(+c.prefs.veces||0)+1;c.prefs.ultima=Date.now()}
// con el juego abierto y Treehouse atrás, el bosque no se dibuja (ver herramientas/armar-ui.py) y la ventana se corre sola
const hayJuego=()=>Object.values(RUN).some(r=>r.jugando);
// con el juego abierto, Treehouse le devuelve a Windows la RAM que no usa (cada 5 min); al juego no lo toca
let ALIVIO=null;const aliviar=()=>{if(!hayJuego()){clearInterval(ALIVIO);ALIVIO=null;return}TH.invoke('aliviar_memoria').catch(()=>{})};
// progreso en el ícono de la barra de tareas (solo cuando cambia un 1%)
let BARRA=-1;const barra=f=>{const p=f==null||!isFinite(f)?null:Math.round(Math.min(1,Math.max(0,f))*100);if(p===BARRA)return;BARRA=p==null?-1:p;TH.invoke('ventana_progreso',{pct:p}).catch(()=>{})};
let FOCO=true;
const verFoco=()=>TH.invoke('ventana',{accion:'foco'}).then(v=>{FOCO=v!==false}).catch(()=>{});
verFoco();THEV.listen('tauri://focus',()=>{FOCO=true});THEV.listen('tauri://blur',()=>{FOCO=false});
setInterval(()=>{if(hayJuego())verFoco()},2000);
// otro juego a pantalla completa adelante (Fortnite, etc.): el bosque no se dibuja y los packs no se revisan en el fondo
let OCUPADA=false;setInterval(()=>{if(FOCO){OCUPADA=false;return}TH.invoke('pantalla_ocupada').then(v=>{OCUPADA=!!v}).catch(()=>{})},5000);
TH_DORMIR=()=>!FOCO&&(hayJuego()||OCUPADA);
// el bosque a full solo mientras lo usás: quieto se dibuja más despacio y atrás de otra ventana casi nada (menos CPU y placa de video)
let TOQUE=performance.now();['pointermove','pointerdown','wheel','keydown','touchstart'].forEach(t=>addEventListener(t,()=>{TOQUE=performance.now()},{passive:true,capture:true}));
THEV.listen('tauri://focus',()=>{TOQUE=performance.now()});
TH_FPS=()=>{const q=performance.now()-TOQUE;if(!FOCO)return q>30e3?4:10;return q>45e3?10:q>12e3?24:0};
let escondida=false;
function esconderse(){if(REAL.esconder===false)return;
  setTimeout(async()=>{await verFoco();if(!hayJuego()||FOCO||(panel&&panel.isConnected&&REAL.obra&&panel===REAL.obra.el&&REAL.obra.reg&&REAL.obra.reg.on))return;escondida=true;TH.invoke('ventana',{accion:'minimizar'}).catch(()=>{})},3000)}
function volverse(){if(!escondida)return;escondida=false;TH.invoke('ventana',{accion:'volver'}).catch(()=>{})}
// mientras Minecraft carga (minutos con muchos mods): barra por tiempo con lo que tardó las otras veces
const mmss=s=>{s=Math.max(0,Math.round(s));return `${Math.floor(s/60)}:${String(s%60).padStart(2,'0')}`};
function abriendoJuego(id,r){if(r.abreIv)return;r.abreT=Date.now();let seg=0;
  TH.invoke('casa_tiempos',{id}).then(t=>{seg=t&&+t.cargaSeg||0}).catch(()=>{});
  r.abreIv=setInterval(()=>{if(r.jugando||!r.activo){clearInterval(r.abreIv);r.abreIv=null;if(r.prog&&r.prog.abre)r.prog=null;pintarObra();return}
    const pasa=(Date.now()-r.abreT)/1000,total=seg>20?seg:0;
    const txt=total?(pasa<total?`faltan ~${mmss(total-pasa)}`:'ya casi'):`van ${mmss(pasa)}`;
    r.prog={abre:true,m:'Abriendo el juego',n:Math.round(Math.min(pasa,total)),total:Math.round(total),txt,bytes:0,bytesTotal:0};
    if(!r.fondo&&total)barra(Math.min(.97,pasa/total));pintarObra()},1000)}
// carpetas de juego de casas que borraste (borrar una casa las deja por si tienen mundos): avisa y las manda a la papelera si querés
const gbTxt=g=>String(g<10?Math.round(g*10)/10:Math.round(g)).replace('.',',');
async function avisoEspacio(){if(OCUPADA){setTimeout(avisoEspacio,10*60e3);return}try{if(localStorage.getItem('th_nolimpiar'))return}catch(e){}
  if(Object.values(RUN).some(r=>r.activo)||document.getElementById('thUpd'))return;
  let L;try{L=await TH.invoke('casas_huerfanas')}catch(e){return}
  const tot=(L||[]).reduce((a,x)=>a+x.gb,0);if(tot<0.3)return;
  const el=document.createElement('div');el.className='board th-muestra';el.setAttribute('role','status');
  el.innerHTML=`Quedaron <b>${gbTxt(tot)} GB</b> de ${L.length>1?L.length+' casas':'una casa'} que borraste. <button class="lnkb" type="button" id="esv">Ver</button> · <button class="lnkb" type="button" id="esn">No avisar más</button>`;
  document.body.appendChild(el);const t=setTimeout(()=>el.remove(),20000);
  el.querySelector('#esv').onclick=()=>{clearTimeout(t);el.remove();panelEspacio(L)};
  el.querySelector('#esn').onclick=()=>{clearTimeout(t);el.remove();try{localStorage.setItem('th_nolimpiar','1')}catch(e){}}}
function panelEspacio(L){const el=openPanel('','','house');
  const pint=()=>{const tot=L.reduce((a,x)=>a+x.gb,0);
    el.innerHTML=head('Espacio de casas borradas',L.length?`${gbTxt(tot)} GB`:'nada')+(L.length?`<p class="lead">Cuando borrás una casa, su carpeta del juego queda por si tenía mundos. Estas son de casas que ya no están en Treehouse:</p><div class="chks">${L.map((x,i)=>`<div class="chk ${x.mundos.length?'aviso':'ok'}"><i aria-hidden="true"></i><div><b>${esc(x.nombre)}</b><p>${gbTxt(x.gb)} GB${x.mundos.length?` · tiene ${x.mundos.length>1?x.mundos.length+' mundos':'un mundo'}: ${esc(x.mundos.slice(0,3).join(', '))}${x.mundos.length>3?'…':''}`:' · sin mundos'}</p></div><button class="x" data-i="${i}">Papelera</button></div>`).join('')}</div><p class="tiny" style="margin-top:8px">Va a la papelera de la compu: si te arrepentís, la recuperás de ahí. El espacio se libera cuando la vaciás.</p>`:'<p class="lead">Listo: no queda ninguna.</p>')+'<div class="foot"><button class="btn" data-close>Cerrar</button></div>';
    el.querySelector('[data-close]').onclick=()=>closePanel();
    el.querySelectorAll('[data-i]').forEach(b=>b.onclick=()=>{const x=L[+b.dataset.i];
      if(x.mundos.length&&b.dataset.ok!=='1'){b.dataset.ok='1';b.textContent='¿Con los mundos? Tocá de nuevo';return}
      b.disabled=true;b.textContent='Moviendo…';
      TH.invoke('huerfana_papelera',{ruta:x.ruta}).then(()=>{toast(`Mandé ${x.nombre} (${gbTxt(x.gb)} GB) a la papelera.`);L.splice(L.indexOf(x),1);pint()},e=>{toast(String(e),7000);b.disabled=false;b.textContent='Papelera'})})};
  pint()}
function nuevoRun(accion){return {accion,pasos:[],log:[],prog:null,preg:null,activo:true,codigo:null,jugando:false,t0:Date.now()}}
let obraPend=false;
function pintarObra(){if(obraPend)return;obraPend=true;requestAnimationFrame(()=>{obraPend=false;const o=REAL.obra;if(o&&panel===o.el)o.render()})}
THEV.listen('motor',e=>{const {casa,dato:d}=e.payload;
  if(casa==='_consulta'){consultaEvento(d);return}
  const r=RUN[casa];const h=casaDe(casa);if(!r)return;
  switch(d.t){
    case 'titulo':r.pasos.push(d.m);r.prog=null;if(h&&h.state==='building'){h.paso=d.m;refreshSign(h)}break;
    case 'progreso':r.prog=d;if(!r.fondo)barra(d.bytesTotal>0?d.bytes/d.bytesTotal:(d.total?d.n/d.total:null));if(h&&h.state==='building'){const n=d.txt?`${d.m||r.pasos[r.pasos.length-1]} · ${d.txt}`:`${r.pasos[r.pasos.length-1]||'Bajando'} · ${d.n} de ${d.total}`;if(n!==h.paso){h.paso=n;refreshSign(h)}}break;
    case 'info':case 'ok':case 'aviso':case 'falla':case 'texto':case 'linea':case 'error':if(d.t==='ok'&&/El juego est[aá] abriendo/.test(d.m||'')&&!r.jugando)abriendoJuego(casa,r);r.log.push({t:d.t,m:d.m});if(r.log.length>80)r.log.shift();break;
    case 'pregunta':case 'escribir':r.preg=d;if(h&&!(REAL.obra&&panel===REAL.obra.el&&REAL.obra.h===h))abrirObra(h);break;
    case 'servidor':if(h){Object.assign(h.casa,{nombre:d.nombre||h.casa.nombre,minecraft:d.minecraft,cargador:d.cargador,version:d.version,direccion:d.direccion,mods:d.mods});h.name=nombreDe(h.casa);h.ver=verTxt(h.casa);refreshSign(h)}break;
    case 'carpeta':if(h)h.casa.carpetaJuego=d.ruta;break;
    case 'instalado':if(h){h.casa.instalada=true;if(d.direccion){if(!h.casa.prefs||typeof h.casa.prefs!=='object')h.casa.prefs={};h.casa.prefs.dirJuego=d.direccion}h.ver=verTxt(h.casa);refreshSign(h)}break;
    case 'jugando':r.jugando=true;barra(null);if(!ALIVIO){setTimeout(aliviar,20e3);ALIVIO=setInterval(aliviar,300e3)}verFoco();if(h){entrando(h);esconderse()}break;
    case 'cerrado':r.jugando=false;if(d.seg!=null)anotarJugado(h,r,d.seg);if(!hayJuego())volverse();if(h){setTimeout(()=>mundoCartel(h),2500);if(h.th){h.th.novT=0}}break;
    case 'reabrir':r.log.push({t:'info',m:'El dueño subió un pack nuevo: lo bajo y vuelvo a abrir.'});r.pasos=[];break;
    case 'arreglo':r.arreglo=d;break;
    case 'manifiesto':r.mani=d;break;
    case 'fin':r.codigo=d.codigo;break;
    case 'salio':r.activo=false;r.preg=null;r.jugando=false;if(d.seg!=null)anotarJugado(h,r,d.seg);if(!hayJuego())volverse();if(r.codigo==null)r.codigo=d.codigo;terminado(casa,r,h);break}
  pintarObra()});

function terminado(id,r,h){
  if(!r.fondo)barra(null);
  if(r.alTerminar){const f=r.alTerminar;r.alTerminar=null;setTimeout(()=>f(r),0)}
  if(!h||r.fondo)return;
  if(h.state==='building'){h.paso=null;h.esperando=false;
    if(r.codigo===0){h.callado=false}
    else{h.callado=true;h.ver=verTxt(h.casa);toast('La casa quedó sin terminar. Tocala para ver qué pasó.',5200)}}
  else if(r.accion==='jugar'&&r.codigo!==0&&window.TEL_ARREGLAR&&h.casa&&h.casa.tipo)window.TEL_ARREGLAR(h,{desde:r.t0});   // Tellurion: no abrió, se arregla
  else if(r.accion==='jugar'&&r.codigo!==0&&!(REAL.obra&&panel===REAL.obra.el))abrirObra(h);
  // ¿se cayó? busca un crash-report (o el hs_err de Java) nuevo desde que arrancó esta vuelta
  if(r.accion==='jugar'&&r.t0)TH.invoke('casa_caida',{id,desde:r.t0}).then(k=>{if(!k)return;r.caida=k;
    // Tellurion: en un mundo propio, si se cayó el juego, se abre solo el arreglador con lo que encontró
    if(window.TEL_ARREGLAR&&h.casa&&h.casa.tipo&&k.tipo==='crash'){window.TEL_ARREGLAR(h,{desde:r.t0,caida:k});return}
    if(REAL.obra&&REAL.obra.h===h&&panel===REAL.obra.el)REAL.obra.render();else abrirObra(h)}).catch(()=>{});
  setTimeout(()=>pingCasa(h),1500)}

// cerrar con algo andando: Treehouse avisa antes (src-tauri no deja cerrar la ventana de una)
function pedirCierre(){
  const act=houses.filter(h=>h.casa&&RUN[h.casa.id]&&RUN[h.casa.id].activo);
  if(!act.length){const el=openPanel('','','house');
    el.innerHTML=head('¿Cerrar Treehouse?','nada está andando')+`<p class="lead">Se cierra el launcher. Tus casas y mundos quedan como están; la próxima vez que lo abras sigue todo igual.</p>
    <div class="foot"><button class="btn" data-close>Volver</button><button class="btn lamp" id="salir">Cerrar Treehouse</button></div>`;
    el.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>closePanel());
    const s=el.querySelector('#salir');s.onclick=()=>TH.invoke('salir');setTimeout(()=>s.focus(),30);return}
  const jug=act.find(h=>RUN[h.casa.id].jugando),h=jug||act[0],r=RUN[h.casa.id];
  const txt=jug?`Minecraft sigue abierto en ${esc(h.name)}. Si cerrás Treehouse, el juego sigue, pero si se cae nadie te avisa qué pasó ni lo arregla.`
    :r.accion==='jugar'?`${esc(h.name)} está abriendo el juego. Si cerrás Treehouse ahora, se corta a la mitad.`
    :`${esc(h.name)} todavía se está ${h.state==='building'?'construyendo':'poniendo al día'}. Si cerrás Treehouse se corta; lo que ya bajó queda para la próxima.`;
  const el=openPanel('','','house');
  el.innerHTML=head('¿Cerrar Treehouse?',jug?'el juego está abierto':'hay una casa trabajando')+`<p class="lead">${txt}</p>
    <div class="foot"><button class="btn lamp" data-close>Dejarlo abierto</button><button class="x" id="salir">Cerrar igual</button></div>`;
  el.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>closePanel());
  el.querySelector('#salir').onclick=()=>TH.invoke('salir')}
THEV.listen('cerrar-pedido',pedirCierre);
{const b=document.createElement('button');b.id='thSalir';b.textContent='salir';b.title='Cerrar Treehouse';b.onclick=pedirCierre;document.body.appendChild(b)}

function entrando(h){const L=$('#launch');$('#launchTxt').textContent=`Entrando a ${h.name}. Cuando cierres Minecraft, Treehouse vuelve.`;
  L.classList.add('on');const c=$('#launchCv'),g=c.getContext('2d');let f=0;const iv=setInterval(()=>{g.clearRect(0,0,16,16);g.drawImage(cvImg(headCanvas(me.cv,f%9===0)),4,3+(f%2),8,8);f++},180);
  setTimeout(()=>{L.classList.remove('on');clearInterval(iv)},3600)}

// antes de abrir el juego: si a la compu le queda poca memoria, avisa y dice quién la ocupa
const RAM_MIN=3;
function memoriaOk(h){const c=h.casa;if(prefDe(c,'noAvisoRam',false))return Promise.resolve(true);
  const gb=x=>String(x).replace('.',',');
  return TH.invoke('memoria_ahora').then(m=>{if(!m||!m.libre||m.libre>=RAM_MIN)return true;
    return new Promise(res=>{const el=openPanel('','','house');let fin=false;const listo=v=>{if(fin)return;fin=true;closePanel();res(v)};
      const pintar=m=>{
        el.innerHTML=head('Le queda poca memoria a la compu',esc(h.name))+`<p class="lead">Hay <b>${gb(m.libre)} GB libres de ${gb(m.total)}</b>. Minecraft con mods necesita varios GB: si abro así, puede andar a tirones o cerrarse.</p>${m.top&&m.top.length?`<p class="tiny" style="margin-top:10px">Lo que más memoria ocupa ahora:</p><div class="chks">${m.top.map(p=>`<div class="chk aviso"><i aria-hidden="true"></i><div><b>${esc(p.nombre)}</b></div><span>${gb(p.gb)} GB</span></div>`).join('')}</div><p class="tiny" style="margin-top:8px">Cerrá lo que no estés usando y tocá «Ya cerré algo».</p>`:''}
        <div class="foot"><button class="x" id="volver">Volver</button><button class="btn" id="otra">Ya cerré algo</button><button class="btn lamp" id="igual">Jugar igual</button></div><p class="tiny" style="margin-top:8px;text-align:right"><button class="lnkb" type="button" id="nomas">No avisar más en esta casa</button></p>`;
        el.querySelector('#volver').onclick=()=>listo(false);
        el.querySelector('#igual').onclick=()=>listo(true);
        el.querySelector('#nomas').onclick=()=>{ponerPref(c,'noAvisoRam',true);listo(true)};
        const o=el.querySelector('#otra');o.onclick=()=>{o.disabled=true;o.textContent='Mirando…';
          TH.invoke('memoria_ahora').then(n=>{if(fin)return;if(n&&n.libre>=RAM_MIN){toast(`Ahora hay ${gb(n.libre)} GB libres. Abro el juego.`);listo(true)}else pintar(n||m)},()=>listo(true))};
        setTimeout(()=>{const b=el.querySelector('#igual');if(b)b.focus()},30)};
      pintar(m)})}).catch(()=>true)}
async function correr(h,accion){const id=h.casa.id;
  if(RUN[id]&&RUN[id].activo&&RUN[id].fondo){const r=RUN[id];r.despues=accion;
    toast(r.accion==='instalar'?`Estoy bajando el pack nuevo de ${h.name}: cuando termine abro el juego solo.`:'Un segundo: estoy revisando si el pack cambió.');return}
  if(RUN[id]&&RUN[id].activo){abrirObra(h);return}
  if(accion==='jugar'&&!await memoriaOk(h))return;
  if(RUN[id]&&RUN[id].activo)return;
  RUN[id]=nuevoRun(accion);
  try{await TH.invoke('motor_correr',{casa:id,accion})}catch(e){RUN[id].activo=false;RUN[id].codigo=-1;RUN[id].log.push({t:'falla',m:String(e)})
    // la casa se armó antes de elegir nombre: se pide acá y se vuelve a probar sola
    if(/elegí tu nombre/.test(String(e))){delete RUN[id];pedirNombre();toast('Primero elegí tu nombre en el juego; después tocá la casa de nuevo.',7000);return}}
  abrirObra(h)}

const CONSEJO={crash:'Si vuelve a pasar, mandale esto al dueño de la casa: con el nombre del mod lo arregla rápido.',
  memoria:'Darle más memoria a la casa suele arreglarlo (Ajustes de la casa).',
  video:'Suele ser el driver de video: actualizarlo o prender el modo rendimiento ayuda.',
  java:'Si se repite, mandale el informe al dueño de la casa.'};
const SALIDA={3:'El link ya no sirve: el dueño lo cambió. Pedile el nuevo y pegalo en Ajustes de la casa.',
  4:'Este servidor pide cuenta original de Minecraft. Tocá tu personaje y entrá con tu cuenta de Microsoft.',
  2:'A la casa le falta el link del dueño o tu nombre. Tocá tu personaje para elegir el nombre; el link va en Ajustes de la casa.'};
// el registro del juego (logs\latest.log), en vivo: se pide de a pedazos mientras la pantalla está abierta
function registroVivo(o){const R=o.reg={on:false,desde:0,n:0,el:document.createElement('div'),iv:null,pidiendo:false,vacio:true};
  R.el.className='th-reg';R.el.tabIndex=0;R.el.setAttribute('aria-label','Registro del juego');
  const clase=l=>/\/(ERROR|FATAL)\]|Exception|^\s+at |^Caused by/.test(l)?'e':/\/WARN\]/.test(l)?'w':'';
  const poner=(txt,cl)=>{const sp=document.createElement('span');if(cl)sp.className=cl;sp.textContent=txt+'\n';R.el.appendChild(sp);R.n++};
  R.pedir=async()=>{if(R.pidiendo||!o.h.casa)return;R.pidiendo=true;
    try{const v=await TH.invoke('casa_registro',{id:o.h.casa.id,desde:R.desde});
      if(v.nuevo){R.el.textContent='';R.n=0;R.vacio=true}
      if(!v.existe){if(R.vacio&&!R.n){poner('Todavía no hay registro: aparece cuando arranca el juego.','v')}}
      else if(v.texto){const abajo=R.el.scrollHeight-R.el.scrollTop-R.el.clientHeight<40;
        if(R.vacio){R.el.textContent='';R.n=0;R.vacio=false}
        for(const l of v.texto.replace(/\r/g,'').replace(/\n$/,'').split('\n'))poner(l,clase(l));
        while(R.n>1500&&R.el.firstChild){R.el.removeChild(R.el.firstChild);R.n--}
        if(abajo)R.el.scrollTop=R.el.scrollHeight}
      R.desde=v.existe?v.hasta:0;R.ruta=v.ruta||R.ruta}
    catch(e){if(!R.n)poner(String(e),'v')}
    R.pidiendo=false};
  R.prender=si=>{R.on=si;clearInterval(R.iv);R.iv=null;
    if(si){R.pedir();R.iv=setInterval(()=>{if(!o.el.isConnected||panel!==o.el){clearInterval(R.iv);R.iv=null;R.on=false;return}R.pedir()},1000)}};
  R.texto=()=>R.el.textContent}
function abrirObra(h){const el=openPanel('','','house');const o={el,h};REAL.obra=o;registroVivo(o);
  o.render=()=>{const r=RUN[h.casa.id];if(!r){closePanel();return}
    const sub=r.accion==='jugar'?(r.caida?'se cayó':r.jugando?'jugando':!r.activo?'terminó':'subiendo a jugar'):(h.state==='building'?'construyendo la casa':'poniéndola al día');
    let s=head(esc(h.name),sub);
    const P=r.pasos.slice(-6);
    s+=`<div class="steps">${P.map((p,k)=>`<div class="stp ${k<P.length-1||!r.activo?'ok':'now'}"><i></i>${esc(p)}</div>`).join('')||'<div class="stp now"><i></i>Arrancando</div>'}</div>`;
    if(r.prog&&r.activo&&!r.preg){const p=r.prog,f=p.bytesTotal>0?p.bytes/p.bytesTotal:(p.total?p.n/p.total:0);
      s+=`<div class="th-bar"><i style="width:${(Math.min(1,f)*100).toFixed(1)}%"></i></div><p class="tiny">${esc(p.m)} · ${p.txt?esc(p.txt):`${p.n} de ${p.total}`}${p.bytesTotal>0?` · ${mb(p.bytes)} de ${mb(p.bytesTotal)}`:''}</p>`}
    if(r.jugando)s+=`<p class="okline">Estás adentro. Cuando cierres Minecraft vuelvo acá y me fijo que haya cerrado bien.</p>`;
    const lg=r.log.filter(x=>['info','ok','aviso','falla'].includes(x.t)).slice(-4);
    if(lg.length)s+=`<div class="th-log">${lg.map(x=>`<p class="${x.t}">${esc(x.m)}</p>`).join('')}</div>`;
    const p=r.preg;
    if(p){const antes=(p.antes||[]).slice(-3);
      s+=`<div class="confirm">${antes.map(a=>`<p class="tiny">${esc(a)}</p>`).join('')}<p class="lead" style="margin:6px 0 10px">${esc(p.m||'¿Seguimos?')}</p>`;
      if(p.t==='pregunta')s+=`<div class="row">${p.botones.map((b,k)=>`<button class="btn ${k===p.defecto?'lamp':''}" data-resp="${k}">${esc(b==='Si'?'Sí':b)}</button>`).join('')}</div></div>`;
      else s+=`<input class="in" id="resp" autocomplete="off"><div class="row" style="margin-top:8px"><button class="btn lamp" id="mandar">Mandar</button><button class="x" id="vacio">Seguir sin escribir</button></div></div>`}
    if(!r.activo){
      const msg=r.codigo===0?(r.accion==='jugar'?`Cerraste el juego. Todo en orden.${r.seg>=60?` Jugaste ${durTxt(r.seg)}.`:''}`:'Casa lista. Tocá el cartel para entrar.'):(SALIDA[r.codigo]||'No se pudo terminar. Lo que pasó está arriba; el registro completo queda en la carpeta de la casa.');
      const k=r.caida;if(!k)s+=`<div class="th-sale">${esc(msg)}</div>`;
      else s+=`<div class="th-caida"><p class="tiny" style="opacity:.8">El juego se cayó. Esto es lo que encontré:</p><p class="lead">${esc(k.que)}</p>${k.mods&&k.mods.length?`<p>Parece que lo tiró: <b>${k.mods.map(esc).join(', ')}</b>.</p>`:''}<p class="tiny">${esc(CONSEJO[k.tipo]||'')}</p><div class="row">${k.ruta?'<button class="x" id="cinf">Ver el informe</button>':''}<button class="x" id="ccop">Copiar para mandar</button>${window.TEL_ARREGLAR&&h.casa&&h.casa.tipo?'<button class="btn lamp" id="carr">Arreglar</button>':''}${k.tipo==='memoria'?'<button class="x" id="cmem">Ajustes de la casa</button>':''}</div></div>`}
    const R=o.reg,conReg=r.accion==='jugar'&&!!h.casa.carpetaJuego;
    if(conReg)s+=`<div class="th-regbar"><button class="x" id="regv">${R.on?'Esconder el registro':'Ver el registro del juego'}</button>${R.on?'<button class="x" id="regc">Copiar</button><button class="x" id="regf">Abrir la carpeta</button>':''}</div>${R.on?'<div id="regslot"></div>':''}`;
    s+=`<div class="foot">${r.activo?`<button class="x" id="cortar">${Date.now()-(r.cortarT||0)<3500?(r.jugando?'¿Cerrar el juego? Tocá de nuevo':'¿Seguro? Tocá de nuevo'):'Cortar'}</button>`+'<button class="x" data-close>Seguir en el fondo</button>':`<button class="btn" data-close>Listo</button>${r.codigo!==0?'<button class="x" id="reg">Abrir la carpeta de la casa</button><button class="x" id="otra">Probar de nuevo</button>':''}`}</div>`;
    const foco=document.activeElement&&document.activeElement.id==='resp'?el.querySelector('#resp').value:null;
    const regTop=R.el.scrollTop,regAbajo=R.el.scrollHeight-R.el.scrollTop-R.el.clientHeight<40;
    el.innerHTML=s;
    {const sl=el.querySelector('#regslot');if(sl){sl.replaceWith(R.el);R.el.scrollTop=regAbajo?R.el.scrollHeight:regTop}}el.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>closePanel());
    const on=(q,fn)=>{const b=el.querySelector(q);if(b)b.onclick=fn};
    const responder=t=>{r.preg=null;TH.invoke('motor_responder',{casa:h.casa.id,texto:String(t)}).catch(e=>toast(String(e)));o.render()};
    el.querySelectorAll('[data-resp]').forEach(b=>b.onclick=()=>responder(b.dataset.resp));
    const ri=el.querySelector('#resp');if(ri){if(foco!=null)ri.value=foco;if(!COARSE)ri.focus();ri.onkeydown=e=>{if(e.key==='Enter')responder(ri.value)}}
    on('#mandar',()=>responder(ri.value));
    on('#cinf',()=>TH.invoke('abrir_carpeta',{ruta:r.caida.ruta}).catch(e=>toast(String(e))));
    on('#carr',()=>window.TEL_ARREGLAR(h,{desde:r.t0,caida:r.caida}));
    on('#ccop',()=>{const k=r.caida,nl=String.fromCharCode(10);const t=`Se me cayó el juego en ${h.name}.${nl}${k.que}${k.mods&&k.mods.length?nl+'Parece que lo tiró: '+k.mods.join(', ')+'.':''}${nl}(Treehouse ${REAL.ver||'?'}, ${new Date().toLocaleString('es-AR',{hour12:false})})`;
      navigator.clipboard.writeText(t).then(()=>toast('Copiado. Pegáselo al dueño de la casa.'),()=>toast('No pude copiar; abrí el informe y mandalo.'))});
    on('#cmem',()=>{closePanel(true);openHouse(h);setTimeout(()=>{const b=panel&&panel.querySelector('#cfg');if(b)b.click()},60)});on('#vacio',()=>responder(''));
    on('#regv',()=>{R.prender(!R.on);o.render();if(R.on)setTimeout(()=>{R.el.scrollTop=R.el.scrollHeight;R.el.scrollIntoView({block:'nearest'})},120)});
    on('#regc',()=>copiar(R.texto(),'Registro copiado: lo que se ve acá.'));
    on('#regf',()=>TH.invoke('abrir_carpeta',{ruta:h.casa.carpetaJuego+'\\logs'}));
    on('#cortar',()=>{if(Date.now()-(r.cortarT||0)>3500){r.cortarT=Date.now();o.render();setTimeout(()=>{if(r.cortarT&&Date.now()-r.cortarT>=3400){r.cortarT=0;o.render()}},3500);return}
      r.cortarT=0;TH.invoke('motor_cortar',{casa:h.casa.id});toast('Corto lo que estaba haciendo.')});
    on('#reg',async()=>{const c=await TH.invoke('casa_config',{id:h.casa.id});TH.invoke('abrir_carpeta',{ruta:c.carpeta})});
    on('#otra',()=>correr(h,h.casa.instalada?'jugar':(r.accion==='jugar'?'jugar':'instalar')))};
  o.render()}

addEventListener('keydown',e=>{if(e.key!=='Enter'||e.repeat||e.target.closest('input,textarea,select,button,a')||(panel&&panel.isConnected)||view.mode!=='forest')return;
  const h=houses[view.focus];if(h&&h.casa&&h.state==='built'){e.preventDefault();openHouse(h)}});

/* ---------- ping: ¿está prendido?, ¿quién está? ---------- */
async function pingCasa(h){const c=h.casa;if(!c||!c.direccion||h.state!=='built')return;
  let r;try{r=await TH.invoke('ping',{direccion:c.direccion,otra:String(prefDe(c,'dirJuego','')||'')})}catch(e){return}
  if(h.casa!==c||h.state!=='built')return;
  const antes=h.pingado?new Set(h.nombres||[]):null,yo=String(REAL.jugador||'').toLowerCase();
  h.calor=!!r.calor;h.dormido=!!r.dormido;h.online=!!r.prendido&&!h.dormido&&!h.calor;h.jug=h.online?(+r.jugadores||0):0;if(+r.max>0&&h.online)h.slots=+r.max;h.nombres=h.online?(r.nombres||[]):[];h.ms=h.online?(r.ms||0):0;h.pingado=true;
  h.setFaces(h.online?(h.nombres.length?h.nombres:Array.from({length:Math.min(h.jug,3)},(_,k)=>'?'+k)).slice(0,3):[]);h.setLit(h.online);refreshSign(h);
  if(antes){const nuevo=h.nombres.find(n=>!antes.has(n)&&n.toLowerCase()!==yo);if(nuevo)friendJoin(h,nuevo)}
  if(h.repintar&&h.casa&&panel&&panel.isConnected)h.repintar()}
const pingTodas=()=>houses.forEach(h=>pingCasa(h));

/* ---------- construir: solo el link del dueño (como el launcher viejo) ---------- */
function consultaEvento(d){const q=REAL.consulta;if(!q)return;
  if(d.t==='manifiesto'){q.m=d;q.err=null}
  if(d.t==='falla'){q.err=d.m}
  if(d.t==='info'){q.info=d.m}
  if(d.t==='salio'){q.corriendo=false;if(q.pend){const e=q.pend;q.pend=null;consultar(e);return}if(!q.m&&!q.err)q.err='No pude leer el servidor.'}
  if(q.render)q.render()}
async function consultar(enlace){const q=REAL.consulta;if(!q)return;
  if(q.corriendo){q.pend=enlace;return}
  q.m=null;q.err=null;q.info=null;q.corriendo=true;q.enlace=enlace;if(q.render)q.render();
  try{await TH.invoke('motor_correr',{casa:'_consulta',accion:'manifiesto',enlace})}catch(e){q.corriendo=false;q.err=String(e);if(q.render)q.render()}}
launch=h=>correr(h,'jugar');

/* ---------- el personaje: nombre (sin cuenta) ---------- */
function guardarNombre(v){REAL.jugador=v;return TH.invoke('jugador_guardar',{nombre:v}).catch(e=>toast(String(e)))}
/* ---------- edificio en obra: tocarlo muestra cómo va ---------- */
{const orig=clickAt;clickAt=function(x,y){const p=pickAt(x,y);
  if(p&&(p.type==='tree'||p.type==='sign')&&p.i===view.focus){const h=houses[p.i];if(h.state==='building'&&h.casa){abrirObra(h);return}}
  orig(x,y)}}


// para probar desde la consola de depuración
window.__real={REAL,RUN,correr,abrirObra,pingTodas,openHouse:h=>openHouse(h),openBuild:(...a)=>openBuild(...a)};


// el pack al día solo: con Treehouse abierto y sin nadie jugando, se fija si el dueño cambió el pack
// y lo baja en el fondo; así "Subir a jugar" abre directo. Nunca mientras hay un juego abierto.
const ALDIA={ultimo:{}};
function correrFondo(h,accion,enlace){const id=h.casa.id;return new Promise(res=>{
  const r=RUN[id]=nuevoRun(accion);r.fondo=true;r.alTerminar=res;
  TH.invoke('motor_correr',{casa:id,accion,enlace:enlace||null}).catch(e=>{r.activo=false;r.codigo=-1;r.log.push({t:'falla',m:String(e)});r.alTerminar=null;res(r)})})}
function despuesDeFondo(h,r){if(r.despues){const a=r.despues;r.despues=null;setTimeout(()=>correr(h,a),300);return true}return false}
async function alDia(h){const c=h.casa;if(!c||c.tipo||!c.instalada||prefDe(c,'bajarSolo',true)===false)return;
  if(hayJuego()||(RUN[c.id]&&RUN[c.id].activo))return;
  ALDIA.ultimo[c.id]=Date.now();
  let enlace;try{enlace=await TH.invoke('casa_enlace',{id:c.id})}catch(e){return}
  const m=await correrFondo(h,'manifiesto',enlace);
  if(despuesDeFondo(h,m))return;
  const nueva=m.mani&&m.mani.version;
  // el dueño a veces cambia mods sin cambiar el número de versión: también cuenta si cambió la cantidad
  const cuantos=m.mani&&m.mani.mods;
  if(m.codigo!==0||!nueva||(String(nueva)===String(c.version||'')&&(!cuantos||+cuantos===+c.mods)))return;
  if(hayJuego())return;
  const r=await correrFondo(h,'instalar');
  if(r.codigo===0){h.ver=verTxt(h.casa);refreshSign(h);if(!despuesDeFondo(h,r)){let q='';try{const K=await TH.invoke('casa_cambios',{id:c.id});if(K&&Date.now()-K.fecha<15*60e3)q=resumenCambios(K)}catch(e){}toast(`Bajé el pack nuevo de ${h.name} (versión ${nueva})${q?': '+q:''}. Cuando subas a jugar, abre directo.`,7000)}}
  else if(!despuesDeFondo(h,r))RUN[c.id].fondo=false}
async function revisarTodas(){if((document.hidden&&hayJuego())||OCUPADA)return;
  for(const h of houses){if(!h.casa)continue;const t=ALDIA.ultimo[h.casa.id]||0;if(Date.now()-t<40*60e3)continue;
    try{await alDia(h)}catch(e){}}}
setTimeout(revisarTodas,3*60e3);setInterval(revisarTodas,10*60e3);

// despertar un servidor dormido sin abrir el juego: el portero lo prende y Treehouse avisa cuando está listo
async function despertarCasa(h){const c=h.casa;if(!c||!c.direccion)return false;
  let ok=false;try{ok=await TH.invoke('despertar',{direccion:c.direccion,otra:String(prefDe(c,'dirJuego','')||'')})}catch(e){}
  if(!ok)return false;
  h.despertando=Date.now();toast(`Desperté ${h.name}. Tarda unos minutos en prender: te aviso cuando esté listo.`,6000);
  const vigilar=async()=>{if(!h.despertando)return;await pingCasa(h);
    if(h.online){h.despertando=0;toast(`${h.name} ya está prendido: podés subir a jugar.`,9000);if(REAL.casaAbierta===h&&REAL.casaRender)REAL.casaRender();return}
    if(Date.now()-h.despertando>12*60e3){h.despertando=0;toast(`${h.name} no prendió en 12 minutos. Probá subir a jugar: si sigue, avisale al dueño.`,9000);return}
    setTimeout(vigilar,15e3)};
  setTimeout(vigilar,20e3);return true}
