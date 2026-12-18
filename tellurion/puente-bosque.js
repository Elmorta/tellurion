/* ---------- Tellurion: el taller del relojero es la cara de Treehouse ----------
   El bosque sigue vivo por dentro (casas, ping, obras, paneles) pero no se dibuja: solo se ve
   cuando bajás al taller de mods (pared, mesa de Modrinth, loro). Lo de afuera (tellurion/puente.js)
   lee todo por window.__bosque. */
document.body.classList.add('tellurion');
let TEL_PASE=0,TEL_ULT=0,telT=0;
const telMods=()=>document.body.classList.contains('mods');
// sin el taller de mods abierto, el bosque no dibuja: las casas igual avanzan (obra, prendido) 4 veces por segundo
const TEL_QUIETO=()=>!telMods();
function telTick(now){const dt=clamp((now-TEL_ULT)/1000,0,.3);TEL_ULT=now;last=now;
  try{houses.forEach(h=>h.update(now,dt))}catch(e){}
  setTimeout(()=>requestAnimationFrame(frame),250)}
// cada vez que una casa cambia (cartel, prendido, amigos, obra) se avisa al taller (agrupado)
const telAviso=()=>{if(telT)return;telT=setTimeout(()=>{telT=0;window.dispatchEvent(new Event('th-casas'))},120)};
{const f=refreshSign;refreshSign=function(h){f(h);telAviso()}}
{const f=buildChar;buildChar=function(cv){f(cv);window.dispatchEvent(new Event('th-skin'))}}
// skins de fábrica = las 9 del juego (client.jar: Steve, Alex, Ari...), no las pintadas del prototipo; se leen cuando el jar ya está
{SKINS.length=0;paintSkin=s=>s&&s.cv?s.cv:cnv(64);if(me.skin>=0){me.cv=cnv(64);buildChar(me.cv)}
 const D=[['steve','wide','Steve'],['alex','slim','Alex'],['ari','wide','Ari'],['efe','wide','Efe'],['kai','wide','Kai'],['makena','wide','Makena'],['noor','wide','Noor'],['sunny','wide','Sunny'],['zuri','wide','Zuri']];
 const cargar=src=>new Promise(ok=>{const i=new Image();i.onload=()=>ok(i);i.onerror=()=>ok(null);i.src=src});
 const probar=async n=>{let v=[];try{v=await TH.invoke('mc_leer',{rutas:D.map(([id,m])=>`assets/minecraft/textures/entity/player/${m}/${id}.png`)})}catch(e){}
   const L=[];for(let i=0;i<D.length;i++){const img=v[i]&&await cargar(v[i]);if(!img)continue;const c=cnv(64);c.getContext('2d').drawImage(img,0,0);L.push({id:D[i][0],name:D[i][2],modelo:D[i][1]==='slim'?'fino':'clasico',cv:c})}
   if(!L.length){if(n<90)setTimeout(()=>probar(n+1),4000);return}
   SKINS.push(...L);if(me.skin>=0)setSkin(Math.min(me.skin,SKINS.length-1))};
 probar(0)}
// al taller de mods solo se baja a propósito (botón u objeto), no con la rueda ni las flechas
{const f=goTaller;goTaller=function(){if(!TEL_PASE&&!telMods())return;(window.__telMallas||[]).splice(0).forEach(m=>m());document.body.classList.add('mods');f()}}
goForest=function(){if(!telMods())return;closePanel();document.body.classList.remove('mods');view.mode='forest';view.sub=null;dive=null;setWhere();telAviso()};
// las flechas son del taller (girar la estantería); el bosque solo las usa en el taller de mods
addEventListener('keydown',e=>{if(telMods()||!/^Arrow/.test(e.key)||e.target.closest('input,textarea,select,.cr'))return;e.stopImmediatePropagation();
  if(!panel&&$('#book').hidden&&window.escena3d){if(e.key==='ArrowLeft')escena3d.girar(-1);if(e.key==='ArrowRight')escena3d.girar(1)}},true);
{const s=$('#goUp span');if(s)s.textContent='volvé al relojero';$('#goUp').onclick=()=>goForest()}   // el botón tenía guardado el goForest viejo
// pegar una lista de mods: el mismo parser de la mesa (prototipo), que además entiende links de CurseForge
{const c0=cleanName;cleanName=function(raw){const u=String(raw).match(/curseforge\.com\/minecraft\/mc-mods\/([^/?#\s]+)/i);return c0(u?u[1]:raw)}}
window.__bosque={houses,view,lista:{parseList:t=>parseList(t),mkey:s=>mkey(s),lev:(a,b)=>lev(a,b),MALIAS},
  get panel(){return panel},panelOpen:()=>!!panel,openPanel:(...a)=>openPanel(...a),closePanel:(...a)=>closePanel(...a),toast:(...a)=>toast(...a),head:(...a)=>head(...a),esc:x=>esc(x),
  openHouse:(h,tab)=>openHouse(h,tab),openBuild:(...a)=>openBuild(...a),openMe:()=>openMe(),abrirObra:h=>abrirObra(h),revisarTodas:()=>revisarTodas(),
  espacio:async()=>{let L;try{L=await TH.invoke('casas_huerfanas')}catch(e){toast(String(e));return}
    if(!(L||[]).length){toast('No hay nada para limpiar: cada carpeta es de una casa que usás.');return}panelEspacio(L)},
  bajarAMods:()=>openSpot('pared'),abrirMods:k=>openSpot(k),
  // modpacks: el panel nuevo (tellurion/modpacks.js) usa los mismos borradores y comandos que la mesa vieja; se guardan solos
  packs:{cargar:()=>cargarTaller(),lista:()=>mesa.drafts,nuevo:(name,ver)=>{mesa.drafts.push({name,ver,mods:[]});return mesa.drafts.length-1},
    borrar:i=>{mesa.drafts.splice(i,1);mesa.draft=Math.min(mesa.draft,Math.max(0,mesa.drafts.length-1))},
    ficha:id=>ALL[id]||null,registrar:p=>registrar(p),traer:ids=>proyectos(ids),buscar:ruta=>MR(ruta),
    resolver:D=>resolverPack(D),crear:D=>casaDePack(D),exportar:D=>exportarPack(D)},   // el búnker ya no se dibuja: sus funciones se abren como paneles desde el taller del relojero
  enfocar:i=>{view.focus=i},REAL,RUN,dormir:()=>TH_DORMIR(),fps:()=>TH_FPS(),skin:()=>me.cv,
  get jugador(){return REAL.jugador||''}};
// textos viejos de Treehouse (casas, bosque, árboles) en paneles y avisos: se dicen con las palabras de Tellurion.
// Solo cambia nodos de texto visibles (nunca clases, rutas ni el nombre interno de la app, que siguen siendo treehouse)
{const L=[['(?:Esta casa|Este mundo) va a ser de [^.]+\\.\\s*',''],['Subir a jugar','Jugar'],['¿La sacamos del bosque','¿Sacamos este mundo del taller'],['Treehouse','Tellurion'],['Construir casa','Nuevo mundo'],['casas nuevas','mundos nuevos'],['La casa nueva','El mundo nuevo'],['la casa nueva','el mundo nuevo'],['Una casa nueva','Un mundo nuevo'],['una casa nueva','un mundo nuevo'],['casa nueva','mundo nuevo'],['Esta casa','Este mundo'],['esta casa','este mundo'],
  ['Esa casa','Ese mundo'],['esa casa','ese mundo'],['de la casa','del mundo'],['a la casa','al mundo'],['La casa','El mundo'],['la casa','el mundo'],['Una casa','Un mundo'],['una casa','un mundo'],
  ['Las casas','Los mundos'],['las casas','los mundos'],['tus casas','tus mundos'],['Casas','Mundos'],['casas','mundos'],['Casa','Mundo'],['casa','mundo'],
  ['en el bosque','en la estantería'],['al bosque','al taller'],['del bosque','del taller'],['el bosque','el taller'],['El bosque','El taller'],['Bosque','Taller'],['bosque','taller'],['árboles','estantes'],['árbol','estante']]
  .map(([a,b])=>[new RegExp('(?<![\\p{L}])'+a+'(?![\\p{L}])','gu'),b]);
 // los nombres que puso el usuario (mundos, instancias, jugador) no se tocan: se tapan antes de traducir y se destapan después
 const nombres=()=>{const S=new Set();try{houses.forEach(h=>h&&h.name&&S.add(String(h.name)))}catch(e){}try{mesa.drafts.forEach(d=>d&&d.name&&S.add(String(d.name)))}catch(e){}
   try{REAL.jugador&&S.add(String(REAL.jugador))}catch(e){}return [...S].filter(x=>x.length>1).sort((x,y)=>y.length-x.length)};
 const hay=/reehouse|asa|bosque|rbol|ubir a jugar/i;
 const dec=t=>{if(!t||!hay.test(t))return t;const g=[];for(const n of nombres())if(t.includes(n))t=t.split(n).join(''+(g.push(n)-1)+'');
   for(const [r,b] of L)t=t.replace(r,b);return g.length?t.replace(/(\d+)/g,(_,i)=>g[i]):t};
 const ATR=['title','aria-label','placeholder'],NO='[data-sin-traducir],input,textarea,script,style';
 const atr=e=>{if(e.closest&&e.closest('[data-sin-traducir]'))return;for(const k of ATR){const v=e.getAttribute&&e.getAttribute(k);if(v){const t=dec(v);if(t!==v)e.setAttribute(k,t)}}};
 const atrs=n=>{if(n.nodeType!==1)return;atr(n);for(const e of n.querySelectorAll('[title],[aria-label],[placeholder]'))atr(e)};
 const texto=x=>{const e=x.parentElement;if(e&&e.closest(NO))return;const t=dec(x.nodeValue);if(t!==x.nodeValue)x.nodeValue=t};
 const pasar=n=>{if(n.nodeType===3){texto(n);return}if(n.nodeType!==1)return;
   const w=document.createTreeWalker(n,NodeFilter.SHOW_TEXT);for(let x;(x=w.nextNode());)texto(x)};
 const dentro=n=>{const e=n.nodeType===1?n:n.parentElement;return e&&e.closest&&e.closest('.panel,#panel,.toast,#toast,#toasts,.th-toast,.th-muestra')};
 // textos visibles solo en paneles y avisos; title/aria-label/placeholder (cartelitos y lectores de pantalla) en toda la página
 new MutationObserver(ms=>{for(const m of ms){if(m.type==='attributes'){atr(m.target);continue}
     if(m.type==='characterData'){if(dentro(m.target))pasar(m.target);continue}for(const n of m.addedNodes){atrs(n);if(dentro(n))pasar(n)}}})
   .observe(document.body,{childList:true,subtree:true,characterData:true,attributes:true,attributeFilter:ATR});
 atrs(document.body);window.__telDec=dec;
 const t0=toast;toast=(m,...r)=>t0(typeof m==='string'?dec(m):m,...r)}
// modpacks: importar .mrpack o el .zip de CurseForge (soltándolo o con un botón) y actualizar la instancia ya creada sin rehacerla
{const viejo=soltarSuelto,base=r=>String(r).split(/[\\/]/).pop().replace(/\.(zip|mrpack)$/i,'');
 const esCF=r=>/\.zip$/i.test(String(r))?TH.invoke('zip_curseforge',{ruta:r}).catch(()=>false):Promise.resolve(false);
 const cf=r=>armar(-1,base(r),'pack',()=>TH.invoke('pack_curseforge',{ruta:r}));
 soltarSuelto=async p=>{const r=p[0];if(await esCF(r)){cf(r);return}return viejo(p)};
 const P=window.__bosque.packs;
 // 0.6.0: lo que se suelta fuera de una zona va al panel Importar; desde ahí se usa el camino de siempre
 {const conCF=soltarSuelto;P.traerArchivo=p=>conCF(p)}
 soltarSuelto=p=>window.TEL_IMPORTAR(p);
 window.__bosque.packs.soltar=p=>soltarSuelto(p);   // también para las pruebas (simula soltar un archivo)
 P.traerInstancia=(inst,mundos,opciones)=>armar(-1,inst.nombre||'Mundo traído','pack',()=>TH.invoke('importar_traer',{inst,mundos,opciones})).then(c=>{if(c)toast(`Traje ${inst.mods} mods de ${inst.launcher}. La instancia original quedó como estaba.`,6000);return c});
 P.traerModrinth=(proyecto,version,nombre)=>armar(-1,nombre||proyecto,'pack',()=>TH.invoke('pack_modrinth',{proyecto,version}));
 window.TEL_IMPORTAR=p=>import('./tellurion/importar.js').then(m=>m.abrir(p||[])).catch(e=>toast(String(e.message||e),6000));
 THEV.listen('tauri://drag-enter',()=>{const z=SOLTAR.zona;if(!(z&&z.isConnected&&SOLTAR.fn))document.body.classList.add('tel-soltando')});
 THEV.listen('tauri://drag-leave',()=>document.body.classList.remove('tel-soltando'));
 THEV.listen('tauri://drag-drop',()=>document.body.classList.remove('tel-soltando'));
 P.importar=async()=>{const r=await TH.invoke('elegir',{titulo:'Modpack para importar',filtro:'Modpack de CurseForge o Modrinth (*.zip;*.mrpack)|*.zip;*.mrpack',carpeta:false}).catch(()=>null);if(!r)return;
   if(/\.mrpack$/i.test(r)){traerPack(-1,r);return}
   if(await esCF(r)){cf(r);return}
   toast('Ese .zip no es un modpack de CurseForge. En la app de CurseForge: abrí el perfil, tocá los tres puntos → Export profile, y elegí ese .zip.',8000)};
 // la instancia que salió de este modpack: la guardada, o una del taller con el mismo nombre
 P.instancia=D=>{let id='';try{id=localStorage.getItem('tel-inst-'+D.name)||''}catch(e){}
   const L=houses.filter(h=>h.casa);return L.find(h=>h.casa.id===id)||L.find(h=>h.casa.importada==='taller'&&h.casa.nombre===D.name)||null};
 P.actualizar=async(D,h)=>{if(RUN[h.casa.id]&&RUN[h.casa.id].activo)throw new Error(`Cerrá el juego de ${h.casa.nombre} y tocá Actualizar todo otra vez.`);
   const r=await resolverPack(D);let conservar=[];try{conservar=(await TH.invoke('casa_mods_modrinth',{id:h.casa.id})).sueltos||[]}catch(e){}
   const c=await TH.invoke('pack_casa',{nombre:h.casa.nombre,cargador:ldr(D.ver).toLowerCase(),minecraft:mcv(D.ver),archivos:r.archivos,reusar:h.casa.id,prueba:false,textos:r.textos,conservar});
   try{localStorage.setItem('tel-inst-'+D.name,h.casa.id)}catch(e){}return {casa:c,faltan:r.faltan||[],n:(r.archivos||[]).length}};
 // crear un mundo = crear su modpack (mesa del relojero): vanilla va como mundo propio; con loader, como pack enlazado a su borrador
 P.versiones=()=>TH.invoke('versiones_minecraft');P.cargadores=mc=>TH.invoke('cargadores_para',{mc});
 P.mundoVanilla=(nombre,mc)=>armar(-1,nombre,'solo',()=>TH.invoke('casa_mundo_nuevo',{nombre,minecraft:mc,cargador:'vanilla'}));
 P.crearMundo=(D,nombre)=>{const usados=new Set(houses.filter(h=>h.casa).map(h=>h.casa.nombre));let n=nombre,k=2;while(usados.has(n))n=nombre+' '+k++;nombre=n;return armar(-1,nombre,'pack',async()=>{const r=await resolverPack(D);
     if(r.faltan&&r.faltan.length)toast(`Quedan afuera ${r.faltan.length}: ${r.faltan.slice(0,3).map(f=>f.nombre||f.mod).join(', ')} (no hay para ${D.ver}).`,7000);
     return TH.invoke('pack_casa',{nombre,cargador:ldr(D.ver).toLowerCase(),minecraft:mcv(D.ver),archivos:r.archivos||[],reusar:null,prueba:false,textos:r.textos||[]})})
   .then(c=>{if(c)try{localStorage.setItem('tel-inst-'+D.name,c.id)}catch(e){}return c})};
 P.packModrinth=(slug,titulo,version)=>armar(-1,titulo,'pack',()=>TH.invoke('pack_modrinth',{proyecto:slug,version:version||null}));
 // creador de modpacks (tellurion/creador.js): llega con los archivos ya resueltos por pack_resolver; acá se arma el mundo como cualquier pack
 P.textosPara=(arch,lo,mc)=>{const T=[],rp=arch.filter(a=>a.carpeta==='resourcepacks'),sh=arch.find(a=>a.carpeta==='shaderpacks');
   if(rp.length)T.push({ruta:'options.txt',texto:'version:'+(DATAVER[mc]||4600)+'\nresourcePacks:'+JSON.stringify(['vanilla',lo==='fabric'||lo==='quilt'?'fabric':'mod_resources',...rp.map(a=>'file/'+a.archivo)])+'\n',lado:'cliente'});
   if(sh){const ir=arch.some(a=>a.slug==='oculus')?'oculus':'iris';T.push({ruta:`config/${ir}.properties`,texto:`enableShaders=true\nshaderPack=${sh.archivo}\n`,lado:'cliente'})}
   return T};
 // armar() enfoca el árbol libre y eso cierra el panel abierto: se deja enfocado de antemano así el creador sigue a la vista con su barra
 const libreQuieto=()=>{const i=libre();if(i>=0)view.focus=i;return i};
 P.crearConArchivos=(nombre,lo,mc,archivos,textos)=>{const usados=new Set(houses.filter(h=>h.casa).map(h=>h.casa.nombre));let n=nombre,k=2;while(usados.has(n))n=nombre+' '+k++;
   return armar(libreQuieto(),n,'pack',()=>TH.invoke('pack_casa',{nombre:n,cargador:lo,minecraft:mc,archivos,reusar:null,prueba:false,textos}))};
 P.vanillaQuieto=(nombre,mc)=>armar(libreQuieto(),nombre,'solo',()=>TH.invoke('casa_mundo_nuevo',{nombre,minecraft:mc,cargador:'vanilla'}));
 P.borrador=h=>{const L=mesa.drafts;for(let i=0;i<L.length;i++){const x=P.instancia(L[i]);if(x&&x.casa&&h.casa&&x.casa.id===h.casa.id)return i}return -1};
 // un mundo importado o traído de otro launcher pasa a tener su modpack: sus jars se reconocen en Modrinth por sha1;
 // los que no están quedan en la carpeta y "Actualizar todo" no los toca
 P.adoptar=async h=>{const c=h.casa,cg=String(c.cargador||'').toLowerCase(),NOM={neoforge:'NeoForge',fabric:'Fabric',forge:'Forge',quilt:'Quilt'};
   if(h.kind==='server')throw new Error('Los mods de un servidor los elige su dueño: se bajan solos al entrar.');
   if(!NOM[cg])throw new Error('Este mundo es sin mods (Minecraft de siempre). Para tener mods, creá uno nuevo con NeoForge o Fabric en la mesa.');
   const r=await TH.invoke('casa_mods_modrinth',{id:c.id});let ids=[...new Set((r.encontrados||[]).map(x=>x.proyecto))],slugs=ids;
   if(ids.length){try{const L=await MR('/projects?ids='+encodeURIComponent(JSON.stringify(ids)));L.forEach(x=>registrar(x));const m=new Map(L.map(x=>[x.id,x.slug]));slugs=ids.map(x=>m.get(x)||x)}catch(e){}}
   await P.cargar();const usados=new Set(mesa.drafts.map(D=>D.name));let n=c.nombre,k=2;while(usados.has(n))n=`${c.nombre} ${k++}`;
   const i=P.nuevo(n,`${NOM[cg]} ${c.minecraft}`);mesa.drafts[i].mods.push(...slugs);
   try{localStorage.setItem('tel-inst-'+n,c.id);localStorage.setItem('tel-sueltos-'+n,JSON.stringify(r.sueltos||[]))}catch(e){}
   return {i,n:slugs.length,sueltos:(r.sueltos||[]).length}};
 // en el panel de cada mundo: "Mods de este mundo" (su modpack si salió de la mesa; si no, la lista de mods de siempre)
 {const oh=openHouse;let hAct=null;
  const poner=el=>{if(!el||!hAct||!hAct.casa)return;const L=el.querySelector('.links');if(!L||L.querySelector('#tl-mods-mundo'))return;
    const b=document.createElement('button');b.className='x';b.id='tl-mods-mundo';b.type='button';b.textContent='Mods de este mundo';const h=hAct;
    b.onclick=async()=>{let i=P.borrador(h);const viejo=()=>{openHouse(h);requestAnimationFrame(()=>panel&&panel.querySelector('#upd')?.click())};
      if(i<0&&h.kind!=='server'){b.disabled=true;b.textContent='Leyendo sus mods…';try{const a=await P.adoptar(h);i=a.i;toast(`Reconocí ${a.n} mods en Modrinth${a.sueltos?`; ${a.sueltos} más no están ahí y se quedan como están`:''}. Ya podés editarlos.`,7000)}catch(e){toast(String(e.message||e),7000);b.disabled=false;b.textContent='Mods de este mundo';return}}
      if(i>=0&&window.TEL_MODPACK)window.TEL_MODPACK(i);else viejo()};L.prepend(b);
    const u=L.querySelector('#upd');if(u){if(h.kind==='server')u.hidden=true;else u.textContent='Historial de mods'}
    // el arreglador: revisa los mods de un mundo propio sin abrir el juego
    if(h.kind!=='server'&&h.casa.tipo&&!L.querySelector('#tl-arreglar')){const a=document.createElement('button');a.className='x';a.id='tl-arreglar';a.type='button';a.textContent='Arreglar';a.onclick=()=>window.TEL_ARREGLAR(h);b.after(a);const v=document.createElement('button');v.className='x';v.id='tl-avanzado';v.type='button';v.textContent='Avanzado';v.onclick=()=>window.TEL_AVANZADO(h);a.after(v)}};
window.TEL_AVANZADO=h=>import('./tellurion/avanzado.js').then(m=>m.abrir(h)).catch(e=>toast(String(e.message||e),6000));
  window.TEL_ARREGLAR=(h,o)=>import('./tellurion/arreglador.js').then(m=>m.abrir(h,o||{})).catch(e=>toast(String(e.message||e),6000));
  new MutationObserver(()=>{if(panel&&panel.isConnected){poner(panel);trabaBorrar(panel);const y=panel.querySelector('#cf #yes');if(y&&y.textContent==='Sí, sacarla')y.textContent='Sí, sacarlo'}}).observe(document.body,{childList:true,subtree:true});
  // no se saca un mundo del taller mientras su juego está abierto o se está instalando
  function trabaBorrar(el){if(el.__telDel)return;el.__telDel=1;el.addEventListener('click',e=>{if(!e.target.closest||!e.target.closest('#del')||!hAct||!hAct.casa)return;const r=RUN[hAct.casa.id];if(!r||!r.activo)return;
    e.stopPropagation();e.preventDefault();toast(r.accion==='jugar'?'El juego de este mundo está abierto: cerralo y después lo sacás del taller.':'Este mundo está bajando o instalando cosas: esperá a que termine y después lo sacás del taller.',7000)},true)}
  openHouse=function(h,tab){hAct=h;return oh.apply(this,arguments)}}
 // si igual un mundo nuevo no entra (más de 6 creados de una vez), se piden más lugares y se recarga el taller para que aparezca
 {const s0=sobra;sobra=c=>{s0(c);pedirArboles(houses.filter(h=>h.casa).length+REAL.sobran.length+2);
   const re=()=>{if(REAL.creando||Object.values(RUN).some(r=>r&&r.activo))return setTimeout(re,3000);let u=0;try{u=+sessionStorage.getItem('tel-recarga')||0}catch(e){}if(Date.now()-u<120000)return;try{sessionStorage.setItem('tel-recarga',String(Date.now()))}catch(e){}location.reload()};setTimeout(re,2500)}}
 // al abrir: siempre hay lugar para los que ya hay y unos cuantos más
 setTimeout(()=>{try{pedirArboles(houses.filter(h=>h.casa).length+REAL.sobran.length+2)}catch(e){}},4000);
 THEV.listen('cf-faltan',e=>{const p=e.payload||{},f=p.faltan||[];
   toast(`${p.nombre}: ${f.length} ${f.length===1?'mod no está':'mods no están'} en Modrinth y ${f.length===1?'quedó':'quedaron'} afuera (${f.slice(0,4).join(', ')}${f.length>4?'…':''}). Si el juego los pide, bajalos de CurseForge y ponelos en la carpeta mods del mundo.`,12000)})}
window.TH_DORMIR=()=>telMods()||TH_DORMIR();window.TH_FPS=()=>TH_FPS();
window.dispatchEvent(new Event('th-bosque'));

 // teclado: al abrir un panel el foco entra en él, Tab no se escapa al taller de atrás, Enter en el nombre crea el mundo y al cerrar el foco vuelve a donde estaba
 {let abierto=null,volver=null;
  const focoEn=el=>[...el.querySelectorAll('button,input,select,textarea,a[href],[tabindex]:not([tabindex="-1"])')].filter(e=>!e.disabled&&!e.hidden&&e.tabIndex>=0&&e.getClientRects().length);
  let ultimo=null;addEventListener('focusin',e=>{if(abierto&&abierto.contains(e.target))ultimo=e.target},true);
  const primero=p=>{const l=focoEn(p);return l.find(e=>e.matches('input:not([type=range]):not([type=checkbox]),textarea'))||l.find(e=>!e.classList.contains('close'))||l[0]};
  new MutationObserver(()=>{const p=panel&&panel.isConnected?panel:null;
    // si el panel se redibujó y se llevó el elemento con foco, el foco vuelve adentro (no al cuerpo de la página)
    if(p&&p===abierto){if(ultimo&&!ultimo.isConnected&&(!document.activeElement||document.activeElement===document.body)){ultimo=null;requestAnimationFrame(()=>{const f=p.isConnected&&!p.contains(document.activeElement)&&primero(p);if(f)f.focus({preventScroll:true})})}return}
    if(p===abierto)return;
    if(p&&!abierto){const a=document.activeElement;volver=a&&a!==document.body?a:null}
    abierto=p;
    if(p)requestAnimationFrame(()=>{if(!p.isConnected||p.contains(document.activeElement))return;const l=focoEn(p);
      const f=l.find(e=>e.matches('input:not([type=range]):not([type=checkbox]),textarea'))||l.find(e=>!e.classList.contains('close'))||l[0];if(f)f.focus({preventScroll:true})});
    else if(volver){const v=volver;volver=null;if(v.isConnected&&(!document.activeElement||document.activeElement===document.body))v.focus({preventScroll:true})}
  }).observe(document.body,{childList:true,subtree:true});
  addEventListener('keydown',e=>{if(!abierto||!abierto.isConnected)return;
    if(e.key==='Escape'&&abierto.contains(e.target)&&e.target.matches('input,select,textarea')){e.preventDefault();e.stopPropagation();closePanel();return}
    if(e.key==='Enter'&&e.target.id==='tl-nom'){const b=abierto.querySelector('.tl-pie button:not([disabled])');if(b){e.preventDefault();b.click()}return}
    if(e.key!=='Tab')return;const l=focoEn(abierto);if(!l.length)return;const i=l.indexOf(document.activeElement);
    if(i<0){e.preventDefault();(e.shiftKey?l[l.length-1]:l[0]).focus();return}
    if(!e.shiftKey&&i===l.length-1){e.preventDefault();l[0].focus()}else if(e.shiftKey&&i===0){e.preventDefault();l[l.length-1].focus()}},true)}
