/* ---------- el taller de verdad: la pared, la mesa y el loro con lo que dice Modrinth ---------- */
// fuera lo inventado del prototipo: mods de muestra, borradores, lo del loro y los marcos de la pared
MODS.length=0;wall.mods.length=0;
for(const fr of room.frames){wallFrames.remove(fr);if(fr.userData.lab)fr.userData.lab.remove()}room.frames.length=0;
for(const o of [ALL,EXTRA,MM,DESC,DEPS,WHY,LONG,LD,ICON_CACHE])for(const k of Object.keys(o))delete o[k];
CAT.length=0;FIGHTS.splice(0,FIGHTS.length,['sodium','embeddium']);
for(const k of Object.keys(LIKEPICK))LIKEPICK[k]=[];
LIKECAT['Jugar con amigos']=['Social','Utilidad'];
secs.splice(0,secs.length,{name:'Siempre van',always:true,mods:[['xaeros-minimap','journeymap'],'jade','appleskin','ferrite-core','modernfix',['sodium','embeddium']]});
FRIEND_DEVS.splice(0,FRIEND_DEVS.length,{who:'una compu común',gpu:'GTX 1650',g:1,ram:8,cores:4,c:1});
loroIn.length=0;mesa.drafts.length=0;mesa.draft=-1;descu.late.length=0;descu.fresh.length=0;descu.upd='todavía no';
// sin "Contame la idea": el pack se arma con las fichas del rumbo, no describiéndolo
for(const q of ['como','idea']){const k=SRCS.findIndex(s=>s[0]===q);if(k>=0)SRCS.splice(k,1)}
{const RE={alexs:'alexs-mobs',friendsfoes:'friends-and-foes',seasons:'serene-seasons',smallships:'small-ships'};for(const x of IDEA)if(x[1].mods)x[1].mods=x[1].mods.map(id=>RE[id]||id)}
wall.review=true;
// la otra mitad del prototipo nombra los mods con apodos: acá van con su slug de Modrinth
const ALIAS={farmers:'farmers-delight',xaero:'xaeros-minimap',backpacks:'sophisticated-backpacks',dh:'distanthorizons',svc:'simple-voice-chat',cca:'createaddition',
  immersive:'immersiveengineering',ferrite:'ferrite-core',supp:'supplementaries',macaw:'macaws-bridges',storage:'storagedrawers'};
const alias=id=>ALIAS[id]||id;
UNI.forEach(u=>{u[3]=Object.fromEntries(Object.entries(u[3]).map(([k,v])=>[alias(k),v]))});
OREOFF.splice(0,OREOFF.length,...OREOFF.map(alias));
for(const k of Object.keys(CFGS)){const n=alias(k);if(n!==k){CFGS[n]=CFGS[k];delete CFGS[k]}}
MKEYS.forEach(r=>{r[0]=alias(r[0])});

const TALLER={cargado:null,ver:{},guardado:'',sacados:new Set(),revisar:[],loro:null,pag:0};
const CARGS=['forge','neoforge','fabric','quilt','liteloader','rift','modloader','risugami','babric','bta-babric','java-agent','legacy-fabric','nilloader','ornithe','datapack','iris','optifine','canvas','vanilla','minecraft'];
const CATIC={Tecnología:'gear',Magia:'book',Mundo:'mountain',Bichos:'paw',Aventura:'sword',Comida:'pot',Construir:'crate',Rendimiento:'bolt',Utilidad:'lens',Social:'speaker',Librería:'jar'};
const CATPESO={Tecnología:2,Magia:2,Mundo:1,Bichos:1,Aventura:1,Construir:.5,Rendimiento:-1};
const GUSTOS={Rendimiento:['optimization'],Construir:['decoration'],Explorar:['adventure','worldgen'],Tecnología:['technology'],Magia:['magic'],Comida:['food'],'Jugar con amigos':['social']};
// los que la mesa nombra sola (Siempre van, Automático, las sugerencias): con su nombre de verdad hasta que conteste Modrinth
const NOMBRES={sodium:'Sodium',embeddium:'Embeddium','ferrite-core':'FerriteCore',modernfix:'ModernFix',entityculling:'Entity Culling',jade:'Jade',appleskin:'AppleSkin',
  'xaeros-minimap':"Xaero's Minimap",journeymap:'JourneyMap',clumps:'Clumps',comforts:'Comforts',chipped:'Chipped',smallships:'Small Ships','alexs-mobs':"Alex's Mobs",
  'friends-and-foes':'Friends&Foes','serene-seasons':'Serene Seasons',terralith:'Terralith',tectonic:'Tectonic'};
const BASE=Object.keys(NOMBRES);
const hexDe=c=>c==null||c===''?null:'#'+((+c)>>>0&0xffffff).toString(16).padStart(6,'0');
const millones=n=>!n?0:n>=1e6?Math.round(n/1e5)/10:Math.round(n/1e3)/1e3;
const verOk=v=>/^\d+\.\d+(\.\d+)?$/.test(v);
const cmpVer=(a,b)=>{const x=a.split('.').map(Number),y=b.split('.').map(Number);for(let i=0;i<3;i++){const d=(x[i]||0)-(y[i]||0);if(d)return d}return 0};
// la misma regla que la foto: así un mod cae en la misma parte venga de donde venga
const catDe=cats=>mrCat((cats||[]).filter(c=>!CARGS.includes(c)));
// en Modrinth muchos se etiquetan "technology" sin serlo (brújulas, cámaras): para el corazón del rumbo
// cuenta solo si el mod aparece en los packs de ese estilo bastante más que en el resto; si no, vale su otra etiqueta
const LIFTS=new Map();
function liftEstilo(id,est){const k=est+'|'+PACKS.length+'|'+MRD.cuando;let L=LIFTS.get(k);
  if(!L){L=new Map();const conE=PACKS.filter(p=>p.es.includes(est)),resto=PACKS.filter(p=>!p.es.includes(est));
    if(conE.length>=3&&resto.length>=3){const c=(ps,x)=>{const n=new Map();for(const p of ps)for(const id of p.mods)n.set(id,(n.get(id)||0)+1);return n};
      const a=c(conE),b=c(resto);for(const [id,n] of a)L.set(id,(n/conE.length)/Math.max(.02,(b.get(id)||0)/resto.length))}
    else L.ok=false;LIFTS.clear();LIFTS.set(k,L)}
  return L.ok===false?9:(L.get(id)||0)}
function catRumbo(m,est){if(!est||!m.mcats||!(CORE[est]||[]).includes(m.cat))return m.cat;
  if(liftEstilo(m.id,est)>=1.5)return m.cat;
  const otra=catDe(m.mcats.filter(c=>c!==est));return (CORE[est]||[]).includes(otra)?'Utilidad':otra}
function asegurar(id){if(!id||ALL[id])return ALL[id];
  return ALL[id]={id,n:NOMBRES[id]||id,by:'',cat:'Utilidad',ic:'crate',pal:palOf('#8a6a4a'),d:'',dl:0,groups:[],note:'',src:'Modrinth',when:'',vids:[]}}
// un resultado de búsqueda, un proyecto entero o una entrada de la pared: todo queda igual en ALL
function normal(p){
  if(p.n!==undefined&&p.pid!==undefined)return{id:p.id,pid:p.pid,n:p.n,d:p.d||'',cats:p.cats||(p.cat?[p.cat]:[]),icono:p.icono,color:p.color,dl:p.dl||0,loaders:p.loaders||null,versiones:p.versiones||null};
  const cats=[...(p.categories||[]),...(p.additional_categories||[])];
  return{id:p.slug,pid:p.project_id||p.id,n:p.title,d:p.description||'',cats:cats.filter(c=>!CARGS.includes(c)),icono:p.icon_url,color:p.color,dl:p.downloads||0,
    loaders:p.loaders||cats.filter(c=>CARGS.includes(c)),versiones:p.game_versions||p.versions||null,by:p.author,fol:p.follows!=null?p.follows:p.followers,
    upd:p.date_modified||p.updated,creado:p.date_created||p.published,lic:p.license&&(p.license.id||p.license),gal:p.gallery&&p.gallery.map(g=>typeof g==='string'?g:g.url),team:p.team}}
function registrar(p){if(!p)return null;const x=normal(p);if(!x.id)return null;const m=asegurar(x.id),cat=catDe(x.cats);
  Object.assign(m,{pid:x.pid||m.pid,n:x.n||m.n,d:x.d||m.d||'',cat,cats:x.cats,mcats:x.cats,ic:CATIC[cat]||'crate',pal:palOf(hexDe(x.color)||'#8a6a4a'),icono:x.icono||m.icono,
    dl:millones(x.dl)||m.dl||0,dlRaw:x.dl||m.dlRaw||0,colorRaw:x.color!=null?x.color:m.colorRaw,cargado:true});
  if(x.loaders&&x.loaders.length)m.loaders=x.loaders;if(x.versiones&&x.versiones.length)m.versiones=x.versiones;
  for(const k of ['by','fol','upd','creado','lic','gal','team'])if(x[k]!=null)m[k]=x[k];
  m.isNew=!!(m.creado&&Date.now()-Date.parse(m.creado)<7*864e5);
  DESC[m.id]=m.d;MM[m.id]=[MM[m.id]?MM[m.id][0]:2,m.loaders&&m.loaders.includes('fabric')?1:0,CATPESO[cat]||0];
  const c=ICON_CACHE[m.id];if(c&&!c.real)delete ICON_CACHE[m.id];
  return m}
async function proyectos(ids){ids=[...new Set(ids)].filter(Boolean);const out=[];
  for(let i=0;i<ids.length;i+=60){const r=await MR(`/projects?ids=${encodeURIComponent(JSON.stringify(ids.slice(i,i+60)))}`);if(Array.isArray(r))out.push(...r)}
  // el autor sale del equipo: un solo pedido para todos
  try{const tids=[...new Set(out.map(p=>p.team).filter(Boolean))];const T=tids.length?await MR(`/teams?ids=${encodeURIComponent(JSON.stringify(tids))}`):[];const due={};
    for(const t of T||[]){const o=(t||[]).find(u=>u.is_owner||u.role==='Owner')||(t||[])[0];if(o&&o.team_id&&o.user)due[o.team_id]=o.user.username}
    out.forEach(p=>{if(due[p.team])p.author=due[p.team]})}catch(e){}
  return out.map(registrar)}

// los íconos: el de Modrinth achicado a 10x10, como un ítem del juego; mientras llega, el dibujo de su categoría
const _glifo=iconCanvas;
iconCanvas=function(mod){if(!mod)return _glifo({id:'_nada',ic:'crate',pal:palOf('#8a6a4a')});const c=_glifo(mod);
  if(mod.icono&&!c.pidio){c.pidio=true;const im=new Image();im.crossOrigin='anonymous';
    im.onload=()=>{try{const t=cnv(40),tg=t.getContext('2d');tg.imageSmoothingQuality='high';tg.drawImage(im,0,0,40,40);
      const g=c.getContext('2d');g.clearRect(0,0,10,10);g.imageSmoothingEnabled=true;g.imageSmoothingQuality='high';g.drawImage(t,0,0,10,10);c.real=true;repintarIcono(mod.id,c)}catch(e){}};
    im.src=mod.icono}
  return c};
function repintarIcono(id,c){for(const fr of room.frames){const u=fr.userData;if(u.mod&&u.mod.id===id){const ic=fr.children[1];if(ic&&ic.material.map)ic.material.map.needsUpdate=true}}
  for(const k of document.querySelectorAll('canvas[data-i]'))if(k.dataset.i===id){const g=k.getContext('2d');g.clearRect(0,0,k.width,k.height);g.drawImage(c,0,0)}}

// qué hay para cada loader y versión: lo de la búsqueda, y exacto cuando ya se preguntó la versión
okFor=(id,ver)=>{const [L,v]=String(ver).split(' ');if(L==='Vanilla')return false;const m=ALL[id];if(!m||!m.cargado)return true;
  if(m.hay&&ver in m.hay)return m.hay[ver];if(m.fotoOk&&ver in m.fotoOk)return m.fotoOk[ver];
  const ls=L==='Quilt'?['quilt','fabric']:[L.toLowerCase()];return(!m.loaders||ls.some(l=>m.loaders.includes(l)))&&(!m.versiones||m.versiones.includes(v))};
// lo automático elige solo mods que salieron en la foto de esa versión o que ya se preguntó que existen ahí:
// la búsqueda de Modrinth trae todas las versiones y loaders juntos, y con eso solo "parece" que hay
deLaFoto=(id,ver)=>{const m=ALL[id];return !!(m&&(m.hay&&m.hay[ver]||m.fotoOk&&m.fotoOk[ver]))};
// cuáles existen de verdad para la versión: lo seguro de la foto sin preguntar, lo dudoso se pregunta a Modrinth
existenEn=async(ids,ver,avance)=>{const s=new Set();
  // la búsqueda de Modrinth junta versiones y loaders (Fabric 1.18.1 + Forge 1.20 "parece" Forge 1.18.1): se pregunta cada uno, y lo que pide
  const sabe=id=>{const m=ALL[id];return !m||m.hay&&ver in m.hay},hay=id=>{const m=ALL[id];return !!(m&&m.hay&&m.hay[ver])};
  if(ldr(ver)==='Vanilla')return s;let h=0,tot=0;
  // de a 3 con un respiro: Modrinth deja 300 pedidos por minuto y esto queda cerca de 200
  const preguntar=async L=>{L=[...new Set(L)].filter(id=>!sabe(id));tot+=L.length;let i=0;if(L.length&&avance)avance(h,tot);
    const uno=async()=>{while(i<L.length){const id=L[i++];await versionDe(id,ver);h++;if(avance&&(h%5===0||h===tot))avance(h,tot);await sleep(600)}};
    await Promise.all([uno(),uno(),uno()])};
  await preguntar(ids.filter(id=>ALL[id]));const deps=id=>(ALL[id].deps||{})[ver]||[];
  await preguntar(ids.filter(hay).flatMap(deps));
  for(const id of ids)if(hay(id)&&deps(id).every(hay))s.add(id);
  return s};
depsDe=(id,ver)=>{const m=ALL[id];return m&&m.deps&&m.deps[ver]?m.deps[ver]:(DEPS[id]||[]).filter(x=>deLaFoto(x,ver))};
// para no recomendar lo que no existe: lo ya preguntado que dio que no (o que pide algo que no hay)
noHay=(id,ver)=>{const no=x=>{const m=ALL[x];return !!(m&&m.hay&&ver in m.hay&&!m.hay[ver])},m=ALL[id];return no(id)||!!(m&&m.deps&&(m.deps[ver]||[]).some(no))};
// la carta del semiautomático espera a que Modrinth confirme la primera; las que siguen se preguntan de antemano.
// Si Modrinth no contesta, la carta sale igual (y se reintenta en un minuto)
porConfirmar=(ids,ver,listo)=>{if(ldr(ver)==='Vanilla'||!ids||!ids.length||!ALL[ids[0]])return false;const F=porConfirmar.falla||(porConfirmar.falla={});
  const sabe=id=>{const m=ALL[id];return !m||Date.now()-(F[id+'|'+ver]||0)<6e4||m.hay&&ver in m.hay&&((m.deps||{})[ver]||[]).every(x=>!ALL[x]||ALL[x].hay&&ver in ALL[x].hay)};
  const k=ids.join(',')+'|'+ver;if(porConfirmar.k!==k&&ids.some(id=>!sabe(id))){porConfirmar.k=k;
    const uno=existenEn(ids.slice(0,1),ver).catch(()=>{}).then(()=>{if(!sabe(ids[0]))F[ids[0]+'|'+ver]=Date.now()});
    uno.then(listo);uno.then(()=>existenEn(ids.slice(1),ver)).catch(()=>{}).finally(()=>{if(porConfirmar.k===k)porConfirmar.k=null})}
  return !sabe(ids[0])};
// antes de armar, la foto tiene que ser la de la versión del pack
fotoLista=async(ver,avisar)=>{if(ldr(ver)==='Vanilla'||TALLER.foto===ver)return;fotoLista.trayendo=true;if(avisar)avisar();
  try{await catalogo(ver);if(TALLER.foto!==ver){const F=fotoGuardada(ver);if(F)usarFoto(F)}}catch(e){toast(`Modrinth no contesta: no pude traer lo de ${ver}.`,4600)}finally{fotoLista.trayendo=false}};
// la versión que bajaría la mesa: tamaño, dependencias y con quién no va
async function versionDe(id,ver){const m=ALL[id];if(!m||!m.pid&&!m.cargado)return null;const [L,v]=ver.split(' ');const ls=L==='Quilt'?['quilt','fabric']:[L.toLowerCase()];
  m.pide=m.pide||{};if(m.pide[ver])return m.pide[ver];
  return m.pide[ver]=(async()=>{let vs;try{vs=await MR(`/project/${encodeURIComponent(m.pid||id)}/version?loaders=${encodeURIComponent(JSON.stringify(ls))}&game_versions=${encodeURIComponent(JSON.stringify([v]))}`)}catch(e){delete m.pide[ver];return null}
    m.hay=m.hay||{};m.vers=m.vers||{};m.deps=m.deps||{};const b=(vs||[]).find(x=>x.version_type==='release')||(vs||[])[0];m.hay[ver]=!!b;
    if(!b){m.deps[ver]=[];return null}
    m.vers[ver]={num:b.version_number,fecha:b.date_published};
    const f=(b.files||[]).find(x=>x.primary)||(b.files||[])[0];if(f&&MM[id])MM[id][0]=Math.max(.1,Math.round(f.size/1e5)/10);
    const req=(b.dependencies||[]).filter(d=>d.dependency_type==='required'&&d.project_id),inc=(b.dependencies||[]).filter(d=>d.dependency_type==='incompatible'&&d.project_id);
    const conoc={};for(const x of Object.values(ALL))if(x.pid)conoc[x.pid]=x.id;
    const falta=[...new Set([...req,...inc].map(d=>d.project_id))].filter(p=>!conoc[p]);
    if(falta.length){try{(await proyectos(falta)).forEach(x=>{if(x)conoc[x.pid]=x.id})}catch(e){}}
    m.deps[ver]=[...new Set(req.map(d=>conoc[d.project_id]).filter(x=>x&&x!==id))];DEPS[id]=m.deps[ver];
    for(const d of inc){const o=conoc[d.project_id];if(o&&!FIGHTS.some(p=>p.includes(id)&&p.includes(o)))FIGHTS.push([id,o])}
    return b})()}

const facetas=(ver,extra)=>{const [L,v]=ver.split(' ');return encodeURIComponent(JSON.stringify([['project_type:mod'],[`categories:${L.toLowerCase()}`],[`versions:${v}`],...(extra?[extra]:[])]))};
const sinLibs=hs=>(hs||[]).filter(h=>!(h.categories||[]).includes('library'));

/* ---- la foto de Modrinth de cada versión: lo más bajado, lo nuevo y lo que traen los modpacks ----
   Una fila por mod, como la del prototipo: [slug,n,by,d,cats,ld,dl,fol,upd,cre,mb,deps,inc,side,fuente,px,occ, icono,color,pid].
   Solo nombres y números: no baja ningún archivo. Unos 50 pedidos, una vez por día y por versión. */
const FOTO_DIA=864e5,LDL={neoforge:'N',fabric:'F',forge:'G',quilt:'Q'};
const FOTO_ADENTRO={ver:'NeoForge 1.21.1',cuando:MRD.cuando,m:MRD.m,p:MRD.p,gal:MRD.gal};
const ladoDe=x=>({required:'r',optional:'o',unsupported:'u'}[x]||'?');
async function sacarFoto(ver){const [L,v]=ver.split(' '),l=L.toLowerCase();
  const fac=(tipo,extra)=>encodeURIComponent(JSON.stringify([[`project_type:${tipo}`],[`categories:${l}`],[`versions:${v}`],...(extra||[])]));
  // 1 · los mods: lo más bajado, lo más seguido, lo último que salió y lo último actualizado
  const hits=new Map(),fuente={};
  for(const [ix,o] of [['downloads',0],['downloads',100],['downloads',200],['downloads',300],['follows',0],['follows',100],['newest',0],['updated',0]]){
    const r=await MR(`/search?limit=100&offset=${o}&index=${ix}&facets=${fac('mod')}`);
    for(const h of r.hits||[])if(!hits.has(h.project_id)){hits.set(h.project_id,h);fuente[h.project_id]=ix}}
  // 2 · los modpacks de cada estilo, y qué mods trae cada uno (sale de su versión, sin bajar el pack)
  const packs=new Map();
  for(const [e] of ESTILOS){if(esTema(e))continue;let r;try{r=await MR(`/search?limit=20&index=downloads&facets=${fac('modpack',[[`categories:${e}`]])}`)}catch(err){continue}
    for(const h of r.hits||[]){const p=packs.get(h.project_id)||{h,es:new Set((h.categories||[]).filter(c=>ESTILOS.some(x=>x[0]===c)))};p.es.add(e);packs.set(h.project_id,p)}}
  const P=[...packs.values()],V={},ids=P.map(p=>p.h.latest_version).filter(Boolean);
  for(let i=0;i<ids.length;i+=50){try{for(const x of await MR(`/versions?ids=${encodeURIComponent(JSON.stringify(ids.slice(i,i+50)))}`)||[])V[x.id]=x}catch(e){}}
  // un pack que dice ser de dos loaders a la vez no sirve para saber qué hay en uno
  const sirve=x=>x&&(x.loaders||[]).includes(l)&&!(x.loaders||[]).some(y=>y!==l&&['fabric','forge','neoforge','quilt'].includes(y))&&(x.game_versions||[]).includes(v);
  // si la última versión de un pack es de otra versión de Minecraft, se pide la que va (hasta 40)
  let extra=0;for(const p of P){if(sirve(V[p.h.latest_version])||extra>=40)continue;extra++;
    try{const vs=await MR(`/project/${p.h.project_id}/version?loaders=${encodeURIComponent(JSON.stringify([l]))}&game_versions=${encodeURIComponent(JSON.stringify([v]))}`);if(vs&&vs[0])p.v=vs[0]}catch(e){}}
  for(const p of P){p.v=p.v||(sirve(V[p.h.latest_version])?V[p.h.latest_version]:null);p.deps=p.v?[...new Set((p.v.dependencies||[]).map(d=>d.project_id).filter(Boolean))]:[]}
  const usados=P.filter(p=>p.deps.length);
  // con pocos modpacks (versiones nuevas) el automático completa con lo más bajado de cada categoría: se traen 100 por categoría
  if(usados.length<60)for(const c of ['technology','magic','adventure','worldgen','mobs','decoration','food','equipment','storage','transportation','utility','optimization','game-mechanics','management']){
    try{const r=await MR(`/search?limit=100&index=downloads&facets=${fac('mod',[[`categories:${c}`]])}`);for(const h of r.hits||[])if(!hits.has(h.project_id)){hits.set(h.project_id,h);fuente[h.project_id]='downloads'}}catch(e){}}
  // 3 · los mods de los packs que no salieron en la búsqueda: de a 100 por pedido
  const faltan=[...new Set(usados.flatMap(p=>p.deps))].filter(id=>!hits.has(id)),proy=new Map();
  for(let i=0;i<faltan.length;i+=100){try{for(const x of await MR(`/projects?ids=${encodeURIComponent(JSON.stringify(faltan.slice(i,i+100)))}`)||[])if(x.project_type==='mod')proy.set(x.id,x)}catch(e){}}
  // 4 · todo en filas
  const filas=[],gal={},ix={},occ={};
  for(const p of usados)for(const id of p.deps)occ[id]=(occ[id]||0)+1;
  const fila=(pid,o,deBusqueda)=>{const cats=deBusqueda?(o.categories||[]):[...(o.categories||[]),...(o.additional_categories||[])];
    const lds=deBusqueda?cats.filter(c=>LDL[c]):(o.loaders||[]);const k=filas.length;ix[pid]=k;
    const g=(o.gallery||[]).map(x=>typeof x==='string'?x:x&&x.url).filter(Boolean).slice(0,3);if(g.length)gal[k]=g;
    filas.push([o.slug,o.title,deBusqueda?o.author||'':'',String(o.description||'').slice(0,200),[...new Set(cats.filter(c=>!CARGS.includes(c)))].join(','),
      lds.filter(x=>x!==l).map(x=>LDL[x]).filter(Boolean).join(''),o.downloads||0,deBusqueda?o.follows||0:o.followers||0,
      String(deBusqueda?o.date_modified:o.updated||'').slice(0,10),String(deBusqueda?o.date_created:o.published||'').slice(0,10),null,[],[],
      ladoDe(o.client_side)+ladoDe(o.server_side),deBusqueda?fuente[pid]:'pack',null,occ[pid]||0,o.icon_url||null,o.color==null?null:o.color,pid])};
  for(const [pid,h] of hits)fila(pid,h,true);
  for(const [pid,x] of proy)fila(pid,x,false);
  const packsF=usados.map(p=>[p.h.title,p.h.slug,p.h.downloads||0,[...p.es].join(','),p.deps.map(id=>ix[id]).filter(x=>x!=null),p.deps.length]);
  return{ver,cuando:new Date().toISOString(),t:Date.now(),fv:2,m:filas,p:packsF,gal}}
// cambia la foto en uso por otra: los mods de la foto quedan con sus números, los modpacks y lo que reconoce en el rumbo
function usarFoto(F){const L=ldr(F.ver).toLowerCase();
  MRD.m=F.m;MRD.p=F.p;MRD.gal=F.gal||{};MRD.cuando=F.cuando;MRD.pared=[];MRNOW=F.t||new Date(F.cuando).getTime();
  for(const k of Object.keys(MRI))delete MRI[k];MRID.length=0;
  for(const m of Object.values(ALL))if(m.mr!=null){delete m.mr;m.occ=0}
  F.m.forEach((r,i)=>{const id=r[0];MRI[id]=i;const m=asegurar(id),cats=r[4]?r[4].split(','):[],cat=mrCat(cats);
    Object.assign(m,{n:r[1]||m.n,by:r[2]||m.by||'',d:r[3]||m.d||'',cat,cats,ic:CATIC[cat]||'crate',cargado:true,dlRaw:r[6]||0});
    if(r[17])m.icono=r[17];if(r[19])m.pid=r[19];if(r[18]!=null){m.colorRaw=r[18];m.pal=palOf(hexDe(r[18]))}else if(!m.colorRaw&&m.colorRaw!==0)m.pal=palOf('#8a7a62');
    m.loaders=[...new Set([...(m.loaders||[]),L,...[...(r[5]||'')].map(c=>Object.keys(LDL).find(k=>LDL[k]===c)).filter(Boolean)])];
    mrPut(m,i);m.isNew=m.age<=14;
(m.fotoOk=m.fotoOk||{})[F.ver]=true;DESC[id]=m.d;LD[id]=LDL[L]+(r[5]||'');
    const mb=r[10];MM[id]=[mb!=null?mb:MM[id]&&!m.mbx?MM[id][0]:1.5,(r[5]||'').includes('F')||L==='fabric'?1:0,cats.includes('optimization')?-.5:mb>25?2:mb>8?1:CATPESO[cat]||0];
    if(mb==null&&!(m.vers&&m.vers[F.ver]))m.mbx=true;else if(mb!=null)m.mbx=false;
    const c=ICON_CACHE[id];if(c&&!c.real&&m.icono)delete ICON_CACHE[id]});
  F.m.forEach(r=>{const id=r[0],de=j=>F.m[j]&&F.m[j][0];
    const need=(r[11]||[]).map(de).filter(x=>x&&x!==id);if(need.length&&!(ALL[id].deps&&ALL[id].deps[F.ver]))DEPS[id]=[...new Set([...(DEPS[id]||[]),...need])];
    for(const j of r[12]||[]){const o=de(j);if(o&&o!==id&&!FIGHTS.some(p=>p.includes(id)&&p.includes(o)))FIGHTS.push([id,o])}});
  const antes=PACKS.map(p=>p.slug);
  PACKS.splice(0,PACKS.length,...F.p.map(([n,slug,dl,es,mods,total],k)=>({k,n,slug,dl,es:es?es.split(','):[],mods:mods.map(j=>F.m[j]&&F.m[j][0]).filter(Boolean),total})));
  for(const x of packsMas().filter(x=>x.ver===F.ver&&!PACKS.some(p=>p.slug===x.slug))){for(const id of x.mods)asegurar(id);PACKS.push(Object.assign({},x,{k:PACKS.length}))}
  tagTemas();
  // el "como tal pack" de cada borrador sigue apuntando al mismo pack
  for(const D of mesa.drafts)if(D.rumbo&&D.rumbo.ref!=null){const s=antes[D.rumbo.ref],k=PACKS.findIndex(p=>p.slug===s);D.rumbo.ref=k>=0?k:null;D._pk=null}
  // los nombres que entiende el rumbo: los que están en algún modpack o en tu pared, los más largos primero
  NAMEIX.length=0;for(const m of Object.values(ALL)){if(m.cat==='Librería')continue;const k=m.n.toLowerCase().replace(/[^a-z0-9áéíóúñ' ]/g,'').trim();
    if(k.length>=4&&((m.occ||0)>0||MODS.includes(m)))NAMEIX.push([k,m.id,(m.occ||0)*10+(m.dl||0)])}
  NAMEIX.sort((a,b)=>b[0].length-a[0].length||b[2]-a[2]);
  // lo que te importa (al crear un pack): lo más bajado de la foto en cada gusto
  for(const [like,cs] of Object.entries(GUSTOS))LIKEPICK[like]=F.m.filter(r=>{const c=(r[4]||'').split(',');return cs.some(x=>c.includes(x))&&(LIKECAT[like]||[]).includes(mrCat(c))}).sort((a,b)=>b[6]-a[6]).slice(0,16).map(r=>r[0]);
  TALLER.foto=F.ver;descu.upd=cuando(MRNOW);avisarDatos()}
TALLER.fotos={};TALLER.fallo={};
const fotoGuardada=ver=>{if(TALLER.fotos[ver])return TALLER.fotos[ver];
  try{const F=JSON.parse(localStorage.getItem('th-foto-'+ver)||'null');return F&&Array.isArray(F.m)&&F.m.length?TALLER.fotos[ver]=F:null}catch(e){return null}};
// la foto de la versión del pack: la guardada si es de hoy; si no, una nueva en el fondo (mientras tanto sirve la vieja)
function catalogo(ver){ver=ver||'NeoForge 1.21.1';if(ldr(ver)==='Vanilla')return Promise.resolve();
  const F=fotoGuardada(ver)||(ver===FOTO_ADENTRO.ver?FOTO_ADENTRO:null);if(F&&TALLER.foto!==ver)usarFoto(F);
  // fv: las fotos de antes de traer categorías se rehacen
  if(F&&F.t&&Date.now()-F.t<FOTO_DIA&&(F.fv>=2||F===FOTO_ADENTRO))return Promise.resolve();
  if(!TALLER.ver[ver]){if(Date.now()-(TALLER.fallo[ver]||0)<10*6e4)return F?Promise.resolve():Promise.reject(new Error('Modrinth no contestó hace un rato'));
    const p=TALLER.ver[ver]=(async()=>{const N=await sacarFoto(ver);if(!N.m.length)throw new Error('Modrinth no trajo nada para '+ver);
      TALLER.fotos[ver]=N;try{localStorage.setItem('th-foto-'+ver,JSON.stringify(N))}catch(e){}
      const D=mesa.drafts[mesa.draft];if(!D||D.ver===ver||TALLER.foto===ver)usarFoto(N)})();
    p.then(()=>{delete TALLER.ver[ver]},()=>{delete TALLER.ver[ver];TALLER.fallo[ver]=Date.now()})}
  return F?(TALLER.ver[ver].catch(()=>{}),Promise.resolve()):TALLER.ver[ver]}
async function traerNuevos(D){const ver=D?D.ver:mesa.vf&&mesa.vf!=='all'?mesa.vf:'NeoForge 1.21.1';if(ldr(ver)==='Vanilla')return 0;
  let r;try{r=await MR(`/search?limit=20&index=newest&facets=${facetas(ver)}`)}catch(e){toast('Modrinth no contesta. Probá en un rato.');return 0}
  const used=usedIds(),nu=[];
  for(const h of sinLibs(r.hits)){const m=registrar(h);if(!m||used.has(m.id)||descu.no.includes(m.id))continue;if(!CAT.some(x=>x[0]===m.id))CAT.push([m.id]);if(!descu.fresh.includes(m.id))nu.push(m.id)}
  descu.fresh.unshift(...nu);descu.upd='recién';return nu.length}
// buscar de a uno (la mesa y las secciones): espera a que dejes de escribir
let buscaT=0,buscaR=null;
function buscarModrinth(q){clearTimeout(buscaT);if(buscaR)buscaR([]);return new Promise(res=>{buscaR=res;buscaT=setTimeout(async()=>{buscaR=null;
  const s=cleanName(q)||q;let r;try{r=await MR(`/search?query=${encodeURIComponent(s)}&limit=6&facets=${encodeURIComponent('[["project_type:mod"]]')}`)}catch(e){res([]);return}
  res((r.hits||[]).map(registrar).filter(Boolean))},280)})}
// pegar una lista: lo que no conoce lo busca en Modrinth
const _findMod=findMod;
findMod=async function(s){const loc=_findMod(s);if(loc&&loc.how==='alias'&&!loc.m)loc.m=asegurar(MALIAS[mkey(s)][0]);if(loc&&loc.how!=='near')return loc;const k=mkey(s);if(k.length<2)return null;
  let r;try{r=await MR(`/search?query=${encodeURIComponent(s)}&limit=5&facets=${encodeURIComponent('[["project_type:mod"]]')}`)}catch(e){return loc}
  const hs=r.hits||[];if(!hs.length)return null;
  const ex=hs.find(h=>[mkey(h.title),mkey(h.slug),mkey(h.title).replace(/^the/,'')].includes(k));if(ex)return{m:registrar(ex),how:'ok'};
  const h=hs[0],n=mkey(h.title),dd=Math.min(lev(k,n),lev(k,mkey(h.slug)));
  return dd<=Math.max(2,k.length/3)||n.includes(k)||k.includes(n)?{m:registrar(h),how:'near'}:null};

// la ficha: números de Modrinth; la versión exacta la pide cuando la mostrás
const LIC={'LicenseRef-All-Rights-Reserved':'Todos los derechos reservados','LicenseRef-Custom':'Propia','LicenseRef-Unknown':'Sin decir'};
function apiReal(id){const m=ALL[id]||asegurar(id);
  if(m.pid&&!m.ficha){m.ficha=true;MR(`/project/${encodeURIComponent(m.pid)}`).then(p=>{if(p&&p.team&&!m.by)return proyectos([p.slug]);registrar(p)}).then(avisarDatos,()=>{m.ficha=false})}
  const fol=m.fol,vr=v=>{if(!m.vers||!(v in m.vers)){if(!okFor(id,v))return null;versionDe(id,v).then(avisarDatos);return null}return m.vers[v]};
  return{real:true,dl:m.dl||0,fol:fol==null?'—':fol>=1000?`${(fol/1000).toFixed(1).replace('.',',')} mil`:fol,upd:m.upd?cuando(Date.parse(m.upd)):'—',
    lic:LIC[m.lic]||String(m.lic||'—').replace(/-only$|-or-later$/,''),seed:0,gal:(m.gal||[]).filter(Boolean),body:`${m.d||''} ${CATTXT[m.cat]||''}`.trim(),
    ver:v=>{const x=vr(v);return x?esc(x.num):'…'},when:v=>{const x=vr(v);return x?cuando(Date.parse(x.fecha)):''}}}

// cuánto pesa el pack: igual que en el prototipo, con los nombres de Modrinth
packStats=function(D,dev=DEV){let mb=0,pesados=0,opt=1,ramOff=0,fast=1;const n=D.mods.length;
  for(const id of D.mods){const m=MM[id]||[2,1,0];mb+=m[0];if(m[2]>=2)pesados++;
    if(id==='sodium'||id==='embeddium')opt+=.55;else if(id==='ferrite-core')ramOff+=.5;else if(id==='modernfix'){ramOff+=.3;fast=.75}else if(m[2]<0)opt+=.05}
  // estimado a partir de lo que piden los modpacks grandes: unos 100 mods andan con 5 o 6 GB y unos 300 con 8 a 10;
  // los FPS bajan de a poco con la cantidad, y más con los mods que suman mundo, bichos o máquinas
  const ram=clamp(Math.ceil(2.5+n*.015+pesados*.02-ramOff),3,16),fps=Math.round(Math.min(85*Math.pow(dev.g,.85),150*dev.c)*Math.min(opt,1.7)/(1+n*.0025+pesados*.004));
  const short=ram>dev.ram-2,tight=ram>dev.ram-3.5,boot=Math.round((18+mb/8+n*.5)*fast/dev.c);
  return{mb,ram,fps,boot,short,tight,feel:short||fps<30?2:tight||fps<50?1:0}};
suggest=function(D){const S=[];if(ldr(D.ver)==='Vanilla')return S;const has=id=>D.mods.includes(id),add=(id,why)=>{if(ALL[id]&&!has(id)&&!S.some(s=>s[0]===id)&&okFor(id,D.ver))S.push([id,why])};
  if(has('farmers-delight'))add('appleskin',"Va con Farmer's Delight");if(has('create'))add('clumps','Menos lag con Create');
  if(!has('sodium')&&!has('embeddium'))add(ldr(D.ver)==='Forge'?'embeddium':'sodium','Más FPS, en cualquier compu');add('ferrite-core','Usa menos RAM');add('modernfix','Arranca más rápido');
  if(D.mods.length>=6&&!has('jade'))add('jade','Te dice qué bloque estás mirando');return S.slice(0,3)};

/* ---- guardar: la pared en pared.json, la mesa en taller.json ---- */
const limpio=D=>{const o={};for(const k of ['name','ver','mods','mode','likes','lim','nope','pins','base','idea','tests','prueba','rumbo','rshut','why','fijas','semi','half','arbol','envios'])if(D[k]!=null)o[k]=D[k];
  if(o.rumbo&&o.rumbo.ref!=null&&PACKS[o.rumbo.ref])o.rumbo=Object.assign({},o.rumbo,{refSlug:PACKS[o.rumbo.ref].slug});return o};
const firma=()=>JSON.stringify({secs,drafts:mesa.drafts.map(limpio),no:descu.no,draft:mesa.draft});
function aPared(m){const r=Object.assign({},m.raw||{});
  Object.assign(r,{id:m.id,pid:m.pid,n:m.n,d:m.d,cat:(m.cats||[])[0]||r.cat||'',cats:m.cats||[],icono:m.icono||null,color:m.colorRaw!=null?m.colorRaw:null,dl:m.dlRaw||0,
    loaders:m.loaders||[],versiones:m.versiones||[],src:m.srcRaw||r.src||'la mesa',nota:m.raw&&m.raw.nota||null,cuando:m.cuando||Date.now(),grupos:m.groups||[]});return r}
let paredT=0;
function guardarPared(){clearTimeout(paredT);paredT=setTimeout(async()=>{let disco=[];try{disco=await TH.invoke('pared_leer')||[]}catch(e){}
  const ids=new Set(wall.mods.map(m=>m.id));for(const x of disco)if(x&&x.id&&!ids.has(x.id)&&!TALLER.sacados.has(x.id))colgarEnPared(x,false);
  TH.invoke('pared_guardar',{lista:wall.mods.map(aPared)}).catch(e=>toast(String(e)))},400)}
setInterval(()=>{if(!TALLER.cargado)return;const f=firma();if(f!==TALLER.guardado){TALLER.guardado=f;TH.invoke('taller_guardar',{datos:JSON.parse(f)}).catch(()=>{})}
  // la foto en uso es la de la versión del pack abierto
  if(panel&&view.sub==='mesa'){const D=mesa.drafts[mesa.draft];if(D&&ldr(D.ver)!=='Vanilla'&&TALLER.foto!==D.ver)catalogo(D.ver).catch(()=>{});revisarDeps();if(mesa.tab==='loro')try{localStorage.setItem('th-loro-visto',String(Date.now()))}catch(e){}}},3000);
// lo que cada mod necesita: se pregunta en el fondo y se suma solo al pack
async function revisarDeps(){if(TALLER.deps)return;TALLER.deps=true;try{
  for(const D of mesa.drafts.slice()){const ver=D.ver;if(ldr(ver)==='Vanilla')continue;
    for(const id of D.mods.slice()){const m=ALL[id];if(!m||m.hay&&ver in m.hay)continue;const antes=okFor(id,ver);await versionDe(id,ver);await sleep(300);
      const faltan=((m.deps||{})[ver]||[]).filter(x=>!D.mods.includes(x));
      if(faltan.length&&mesa.drafts.includes(D)&&D.ver===ver){D.mods.push(...faltan);toast(`Sumé ${faltan.map(x=>ALL[x].n).join(' y ')} a ${D.name}: lo necesita ${m.n}.`,4400);avisarDatos()}
      else if(antes!==okFor(id,ver))avisarDatos()}}}finally{TALLER.deps=false}}
let datosT=0;
function avisarDatos(){clearTimeout(datosT);datosT=setTimeout(()=>{if(panel&&view.sub==='mesa')panel.dispatchEvent(new Event('th-datos'))},150)}

/* ---- la pared: los marcos de verdad, de a 18 por vez ---- */
const POR_PAG=18;
frameAt=function(i){const j=i%POR_PAG,col=j%6,row=Math.floor(j/6);return new V3(RX-5+col*2,FY+6.2-row*1.75,-6.94)};
function verPagina(p){const n=Math.max(1,Math.ceil(MODS.length/POR_PAG));TALLER.pag=clamp(p,0,n-1);
  room.frames.forEach((fr,i)=>{const u=fr.userData;delete u.drop;const en=Math.floor(i/POR_PAG)===TALLER.pag&&wall.mods.includes(u.mod);
    fr.visible=en;if(en){fr.position.copy(frameAt(i));fr.rotation.z=0;delete u.fall}else fr.position.y=-200})}
function colgarEnPared(raw,anim){const m=registrar(raw);if(!m)return null;m.raw=raw;m.srcRaw=raw.src;m.cuando=raw.cuando||Date.now();m.when=cuando(m.cuando);
  m.note=raw.nota&&!/^\//.test(raw.nota)?raw.nota:'';m.src=raw.src==='el loro'?'el loro':'la mesa';m.groups=Array.isArray(raw.grupos)?raw.grupos.slice():m.groups||[];m.vids=[];
  if(wall.mods.includes(m))return m;
  let i=MODS.indexOf(m);wall.mods.push(m);
  if(i<0){MODS.push(m);i=MODS.length-1;if(anim)verPagina(Math.floor(i/POR_PAG));const g=addFrame3D(m,i,anim);if(Math.floor(i/POR_PAG)!==TALLER.pag){g.visible=false;g.position.y=-200;delete g.userData.drop}}
  else verPagina(anim?Math.floor(i/POR_PAG):TALLER.pag);
  return m}
function colgarDesdeMesa(id,src){const m=ALL[id];if(!m||wall.mods.includes(m))return false;TALLER.sacados.delete(id);
  colgarEnPared({id:m.id,pid:m.pid,n:m.n,d:m.d,cats:m.cats||[],icono:m.icono||null,color:m.colorRaw,dl:m.dlRaw||0,loaders:m.loaders||[],versiones:m.versiones||[],src:src==='el loro'?'el loro':'la mesa',nota:null,cuando:Date.now()},true);
  guardarPared();return true}
function sacarDePared(m){const i=wall.mods.indexOf(m);if(i<0)return;wall.mods.splice(i,1);TALLER.sacados.add(m.id);
  const fr=room.frames[MODS.indexOf(m)];if(fr)fr.userData.fall=performance.now();guardarPared()}

async function leerRevisar(){try{TALLER.revisar=await TH.invoke('loro_revisar')||[]}catch(e){TALLER.revisar=[]}try{TALLER.videos=await TH.invoke('loro_videos')||[]}catch(e){TALLER.videos=[]}}
function armarLoro(){loroIn.length=0;let visto=0;try{visto=+localStorage.getItem('th-loro-visto')||0}catch(e){}
  // los videos que miró: lo que colgó (si sigue en la pared) y lo que no tuvo claro
  const V=(TALLER.videos||[]).slice().reverse().slice(0,10),deVideo=new Set(V.map(v=>v.url));
  for(const v of V){const its=(v.items||[]).filter(i=>i.id&&ALL[i.id]),dud=(v.items||[]).filter(i=>!i.id),nw=(v.cuando||0)>visto?1:0;
    if(its.length)loroIn.push(mkEntry({src:v.sitio||'Video',kind:'top',when:cuando(v.cuando),title:v.titulo||v.url,dur:v.dur||'',seed:(v.cuando||7)%97,isNew:nw,
      reply:`Encontré ${(v.items||[]).length} y colgué ${its.length} en la pared.${dud.length?` ${dud.length===1?'Uno no lo tuve claro':`${dud.length} no los tuve claros`}: te pregunté por Telegram.`:''}`,
      items:its.map(i=>[i.t||null,i.id,3,i.como||''])}));
    for(const i of dud)loroIn.push(mkEntry({src:v.sitio||'Video',kind:'none',when:cuando(v.cuando),title:`${v.titulo||v.url}${i.t?` · ${i.t}`:''}`,dur:i.t||'',seed:(v.cuando||7)%97,isNew:nw,cands:[],
      how:`${i.como||''}.${(i.cands||[]).length?` Puede ser ${i.cands.map(c=>c.n).join(', ')}.`:''}`,done:'Te lo pregunté por Telegram con botones. Si no es ninguno, buscalo en la mesa.'}))}
  const L=wall.mods.filter(m=>m.srcRaw==='el loro'&&!deVideo.has(m.note)).sort((a,b)=>(b.cuando||0)-(a.cuando||0)).slice(0,15);
  for(const m of L)loroIn.push(mkEntry({src:'Telegram',kind:'one',dur:'',when:cuando(m.cuando),title:m.n,isNew:(m.cuando||0)>visto?1:0,
    items:[[null,m.id,3,m.note?`le mandaste ${/^https?:/.test(m.note)?'un link':`“${m.note.slice(0,40)}”`}`:'le mandaste el link de Modrinth']]}));
  for(const r of TALLER.revisar.slice().reverse().slice(0,10))loroIn.push(mkEntry({src:'Telegram',kind:'none',dur:'',when:cuando(r.cuando),title:String(r.texto||'').slice(0,80),isNew:(r.cuando||0)>visto?1:0,
    cands:[],how:'No es un link de Modrinth, así que no sé qué mod es.',done:'Está en el cofre por revisar, en la pared.'}))}
// estandartes: los grupos inventados afuera
{const malos=['Con Fran','Para la próxima','Pack de magia'],libres=['Tecnología','Magia','Mundo','Utilidad','Rendimiento','Comida'];
  for(const k of malos)delete OWN[k];
  const vis=new Set();BKEYS=BKEYS.map(k=>{if(malos.includes(k)||!(BAN[k]||OWN[k])||vis.has(k))k=libres.find(x=>BAN[x]&&!vis.has(x)&&!BKEYS.includes(x))||libres.find(x=>!vis.has(x));vis.add(k);return k});
  redrawBanners();saveBan()}
function grupoDef(n){const D=Object.keys(DYE),h=[...n].reduce((a,c)=>(a*31+c.charCodeAt(0))>>>0,7),P=PATS.map(p=>p[0]);
  const base=D[h%D.length],otro=D[(h>>4)%D.length]===base?(base==='black'?'white':'black'):D[(h>>4)%D.length];return[base,[P[(h>>8)%P.length],otro],['border',base==='black'?'white':'black']]}

async function cargarTaller(){if(TALLER.cargado)return TALLER.cargado;return TALLER.cargado=(async()=>{
  let pared=[],t={};try{pared=await TH.invoke('pared_leer')||[]}catch(e){}try{t=await TH.invoke('taller_leer')||{}}catch(e){}
  for(const x of pared)if(x&&x.id)colgarEnPared(x,false);verPagina(0);
  if(Array.isArray(t.secs))secs.splice(0,secs.length,...t.secs);
  if(Array.isArray(t.drafts))mesa.drafts.push(...t.drafts.filter(D=>D&&D.name&&Array.isArray(D.mods)));
  for(const D of mesa.drafts)if(D.rumbo&&D.rumbo.refSlug!=null){const k=PACKS.findIndex(p=>p.slug===D.rumbo.refSlug);D.rumbo.ref=k>=0?k:null}
  mesa.draft=mesa.drafts.length?clamp(t.draft|0,0,mesa.drafts.length-1):-1;if(Array.isArray(t.no))descu.no.push(...t.no);
  await leerRevisar();armarLoro();
  const ids=[...BASE,...secs.flatMap(x=>x.mods.flatMap(itIds)),...mesa.drafts.flatMap(D=>D.mods)];ids.forEach(asegurar);
  TALLER.guardado=firma();
  // lo que no está en la pared se pide a Modrinth en el fondo
  proyectos(ids.filter(id=>!ALL[id].cargado)).then(()=>{for(const x of IDEA)if(x[1].mods)x[1].mods=x[1].mods.filter(id=>ALL[id]&&ALL[id].cargado);avisarDatos()}).catch(()=>{});
  // si quedó alguna casa de prueba vieja, sigue sirviendo para la próxima prueba
  estadoLoro()})()}

/* ---- la pared: estante con buscar, estandartes y el cofre por revisar ---- */
openPared=function(withChest){const el=openPanel('','shelf','pared');let showRev=!!withChest,nuevo=false,busca=null;
  const render=()=>{const cats=[...new Set(wall.mods.map(m=>m.cat))];const n=wall.mods.filter(wallMatch).length,pags=Math.ceil(MODS.length/POR_PAG),rv=TALLER.revisar.length;
    el.innerHTML=`<div class="row1"><div class="ttl">La pared<small>${!wall.mods.length?'vacía todavía':wall.q||wall.filter?`${n} de ${wall.mods.length}`:`${wall.mods.length} mods`}${wall.mods.length?' · tocá un marco':''}</small></div>
      <input class="in" id="q" placeholder="Buscar en la pared…" value="${esc(wall.q)}" autocomplete="off">
      ${pags>1?`<span class="pgs"><button class="mb sq" id="pga" ${TALLER.pag?'':'disabled'} aria-label="Marcos anteriores">‹</button><small>${TALLER.pag+1} de ${pags}</small><button class="mb sq" id="pgb" ${TALLER.pag<pags-1?'':'disabled'} aria-label="Marcos siguientes">›</button></span>`:''}
      <button class="rvchip" id="chest"><canvas data-g="chest"></canvas>Por revisar · ${rv}</button>
      ${XBTN()}</div>
    <div class="banners">${[...cats,...Object.keys(OWN)].map(c=>`<button class="banner ${wall.filter===c?'on':''}" data-f="${esc(c)}"><canvas data-bn="${esc(c)}" width="20" height="40"></canvas>${esc(c)}</button>`).join('')}
      ${nuevo?`<span class="banner new ngf"><input class="in" id="ngn" placeholder="Nombre del grupo" maxlength="24" autocomplete="off"></span>`:'<button class="banner new" id="ng"><i></i>Grupo nuevo</button>'}</div>
    ${!wall.mods.length?'<p class="none">Acá cuelgan los mods que guardás: desde la mesa (Guardar en la pared) o mandándole un link de Modrinth al loro.</p>':n?'':'<p class="none">Nada con ese nombre en la pared. En la mesa lo buscás en Modrinth.</p>'}
    <div id="rev"></div>`;
    el.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>closePanel());
    el.querySelectorAll('canvas[data-g]').forEach(c=>{c.width=10;c.height=10;c.getContext('2d').drawImage(glyph(c.dataset.g),0,0)});bannerCanvases();
    const q=el.querySelector('#q');q.oninput=()=>{wall.q=q.value;const pos=q.selectionStart;render();const q2=el.querySelector('#q');q2.focus();q2.setSelectionRange(pos,pos)};
    el.querySelectorAll('[data-f]').forEach(b=>b.onclick=()=>{wall.filter=wall.filter===b.dataset.f?null:b.dataset.f;render()});
    const pa=el.querySelector('#pga'),pb=el.querySelector('#pgb');if(pa)pa.onclick=()=>{verPagina(TALLER.pag-1);render()};if(pb)pb.onclick=()=>{verPagina(TALLER.pag+1);render()};
    const ng=el.querySelector('#ng');if(ng)ng.onclick=()=>{nuevo=true;render();el.querySelector('#ngn').focus()};
    const ngn=el.querySelector('#ngn');if(ngn){const ok=()=>{const v=ngn.value.trim();nuevo=false;if(v&&!BAN[v]&&!OWN[v]){OWN[v]=grupoDef(v);saveBan();toast(`Grupo nuevo: ${v}. Abrí un mod de la pared y sumalo.`,4200)}render()};
      ngn.onkeydown=e=>{if(e.key==='Enter')ok();if(e.key==='Escape'){nuevo=false;render()}};ngn.onblur=ok}
    el.querySelector('#chest').onclick=()=>{showRev=!showRev;chest.userData.open=showRev;renderRev()};
    renderRev()};
  const renderRev=()=>{const r=el.querySelector('#rev');if(!r)return;const L=TALLER.revisar;
    if(!showRev){r.innerHTML='';return}
    r.innerHTML=`<div class="review">${L.length?L.map((x,k)=>{const t=String(x.texto||''),url=/^https?:\/\//.test(t);
      return `<div><span>${esc(url?t.replace(/^https?:\/\/(www\.)?/,'').slice(0,46)+(t.length>54?'…':''):`“${t.slice(0,60)}”`)}<br><small>se lo mandaste al loro ${esc(cuando(x.cuando))}</small></span><span class="row">${url?`<button class="btn" data-ab="${k}">Abrir</button>`:''}<button class="btn" data-bu="${k}">Buscar en Modrinth</button><button class="x" data-ti="${k}" style="color:var(--ink-soft)">Tirar</button></span>
        ${busca&&busca.k===k?`<div class="mrs" style="flex-basis:100%">${busca.res==null?'<small>Buscando…</small>':busca.res.length?busca.res.map(m=>`<div class="mr"><canvas width="10" height="10" data-i="${esc(m.id)}"></canvas><span><b>${esc(m.n)}</b><small>${esc(m.d.slice(0,90))}</small></span><button class="btn" data-co="${esc(m.id)}" ${wall.mods.includes(m)?'disabled':''}>${wall.mods.includes(m)?'Ya está':'Colgar'}</button></div>`).join(''):'<small>No encontré nada parecido.</small>'}</div>`:''}</div>`}).join('')
      :'<div><span>El cofre está vacío.<br><small>Lo que le mandes al loro y no sea un link de Modrinth cae acá.</small></span></div>'}</div>`;
    r.querySelectorAll('canvas[data-i]').forEach(c=>c.getContext('2d').drawImage(iconCanvas(ALL[c.dataset.i]),0,0));
    const quitar=async k=>{TALLER.revisar.splice(k,1);busca=null;try{await TH.invoke('loro_revisar_guardar',{lista:TALLER.revisar})}catch(e){toast(String(e))}armarLoro();render()};
    r.querySelectorAll('[data-ab]').forEach(b=>b.onclick=()=>TH.invoke('abrir_carpeta',{ruta:String(L[+b.dataset.ab].texto)}));
    r.querySelectorAll('[data-ti]').forEach(b=>b.onclick=()=>quitar(+b.dataset.ti));
    r.querySelectorAll('[data-bu]').forEach(b=>b.onclick=async()=>{const k=+b.dataset.bu,t=String(L[k].texto||'');busca={k,res:null};renderRev();
      const s=/^https?:/.test(t)?decodeURIComponent(t.split(/[?#]/)[0].split('/').filter(Boolean).pop()||'').replace(/[-_]+/g,' '):t;
      const res=await buscarModrinth(s);if(busca&&busca.k===k){busca.res=res;renderRev()}});
    r.querySelectorAll('[data-co]').forEach(b=>b.onclick=()=>{const id=b.dataset.co;if(colgarDesdeMesa(id,'el loro')){toast(`${ALL[id].n} quedó en la pared.`);const k=busca.k;quitar(k)}})};
  render();chest.userData.open=!!withChest};

/* ---- el libro de cada mod ---- */
const LDN={neoforge:'NeoForge',forge:'Forge',fabric:'Fabric',quilt:'Quilt'};
openBook=function(m,from){bookFrom=from;const B=$('#book');B.hidden=false;B.classList.remove('closing');
  const grupos=Object.keys(OWN),vs=(m.versiones||[]).filter(verOk).sort(cmpVer),cg=(m.loaders||[]).map(l=>LDN[l]).filter(Boolean);
  const rango=vs.length?`${cg.join(', ')}${cg.length?' · ':''}Minecraft ${vs[0]===vs[vs.length-1]?vs[0]:`${vs[0]} a ${vs[vs.length-1]}`}`:'';
  const nota=m.note&&!/^https?:/.test(m.note)?m.note:'';
  B.innerHTML=`<div class="spread"><div class="page l"><canvas class="bigicon" width="10" height="10"></canvas><h3>${esc(m.n)}</h3><div class="by">${m.by?`de ${esc(m.by)} · `:''}${esc(m.cat)}</div>
    <div class="hand">${esc(nota||'Sin nota.')}</div><div class="k">Grupos</div><div class="tags">${grupos.length?grupos.map(g=>`<button class="tag gb ${(m.groups||[]).includes(g)?'on':''}" data-gr="${esc(g)}">${esc(g)}</button>`).join(''):'<span class="by">Los grupos se arman desde la pared, con Grupo nuevo.</span>'}</div>
    <div class="k">Versiones</div><div class="vers">${LOADERS.map(v=>okFor(m.id,v)?`<i>✓</i>${v}`:`<i style="color:#922b1d">·</i>${v}`).join('<br>')}${rango?`<br><span class="by">${esc(rango)}</span>`:''}</div>
    <div class="k">Guardado</div><div class="by">${m.cuando?`${cuando(m.cuando)}, `:''}${m.srcRaw==='el loro'?'lo trajo el loro':'desde la mesa'}</div></div>
    <div class="page r"><div class="k" style="margin-top:4px">De qué se trata</div><p class="by bkd">${esc(m.d||'Modrinth no dice nada.')}</p>
    ${m.note&&/^https?:/.test(m.note)?`<div class="k">Lo que le mandaste al loro</div><p class="by"><a href="${esc(m.note)}" target="_blank" rel="noopener">${esc(m.note.replace(/^https?:\/\/(www\.)?/,'').slice(0,48))}</a></p>`:''}
    <div class="bookbtns"><button class="btn lamp" id="bk1">Llevar a la mesa</button><button class="btn" id="bk2">Sacar de la pared</button><a class="btn" href="https://modrinth.com/mod/${encodeURIComponent(m.id)}" target="_blank" rel="noopener">Ver en Modrinth</a></div></div>${XBTN('id="bk3"')}</div>`;
  B.querySelector('.bigicon').getContext('2d').drawImage(iconCanvas(m),0,0);
  B.querySelectorAll('[data-gr]').forEach(b=>b.onclick=()=>{const g=b.dataset.gr;m.groups=m.groups||[];const k=m.groups.indexOf(g);if(k<0)m.groups.push(g);else m.groups.splice(k,1);b.classList.toggle('on',k<0);guardarPared()});
  B.querySelector('#bk1').onclick=()=>{mesa.carry=m.id;closeBook();toast(`${m.n} va a la mesa.`);setTimeout(()=>openMesa(),350)};
  B.querySelector('#bk2').onclick=()=>{closeBook();if(!wall.mods.includes(m))return;sacarDePared(m);if(bookFrom)bookFrom.classList.add('gone');setTimeout(()=>{if(panel&&view.sub==='pared')openPared()},450);toast(`Saqué ${m.n} de la pared.`)};
  B.querySelector('#bk3').onclick=closeBook;B.onclick=e=>{if(e.target===B)closeBook()}};

/* ---- la mesa: espera a que esté leído lo guardado y pide a Modrinth lo de la versión ---- */
const _mesa=openMesa;
openMesa=async function(){await cargarTaller();if(mesa.carry)asegurar(mesa.carry);_mesa();const D=mesa.drafts[mesa.draft];
  catalogo(D?D.ver:'NeoForge 1.21.1').catch(()=>toast('Modrinth no contesta: Descubrir queda vacío por ahora.'))};
/* ---- la otra mitad del pack, hecha archivos: misiones, recetas, ajustes, teclas, mundo y look ----
   Cada parte suma sus mods (los resuelve Modrinth como al resto) y deja textos con su ruta adentro del juego
   y de qué lado van: "cliente" (solo la compu), "servidor" (solo el server) o "ambos". */
Object.assign(HALFNEED,{quests:['Odyssey Quests'],unify:['Almost Unified'],kube:['KubeJS','Rhino'],look:['Iris']});
// Stay True no está en Modrinth: en su lugar va Better Leaves
TEXS.splice(0,TEXS.length,['Fresh Animations','Los bichos se mueven mejor (va con Entity Model Features).'],['Better Leaves','Hojas tupidas, con volumen.'],['Faithful 32x','Las de siempre, al doble de resolución.']);
const TEXSLUG={'Fresh Animations':'fresh-animations','Better Leaves':'better-leaves','Faithful 32x':'faithful-32x'};
const SHADSLUG={'Complementary Reimagined':'complementary-reimagined',BSL:'bsl-shaders',Bliss:'bliss-shader'};
// solo los ajustes que sé dónde van de verdad
for(const k of Object.keys(CFGS))delete CFGS[k];
Object.assign(CFGS,{sodium:[['Distancia de dibujo','range',[4,32,12],'chunks'],['Nubes','tog',true]],
  'simple-voice-chat':[['Hablar','seg',['Apretando una tecla','Siempre abierto'],0],['Distancia de voz','range',[8,64,48],'bloques']],
  create:[['Límite de bloques que se mueven juntos','range',[256,4096,2048],'bloques']]});
CFGS.embeddium=CFGS.sodium;
// lo guardado antes con cosas que ya no están (Stay True, aparecer cerca de una aldea)
const _halfOf=halfOf;
halfOf=function(D){const H=_halfOf(D);if(H.world.spawn==='aldea')H.world.spawn='azar';if(!D.testing)H.quests.busy=false;H.look.tex=H.look.tex.filter(n=>TEXSLUG[n]);H.keys.fix=H.keys.fix||{};return H};
// el id de un mod adentro del juego casi siempre es su slug, sin guiones o con guion bajo
const modids=s=>[...new Set([s,s.replace(/-/g,''),s.replace(/-/g,'_')])];

/* teclas: las de verdad salen del options.txt de la casa de prueba, después de abrir el juego una vez */
const TVAN={attack:'Atacar',use:'Usar',forward:'Adelante',back:'Atrás',left:'Izquierda',right:'Derecha',jump:'Saltar',sneak:'Agacharse',sprint:'Correr',inventory:'Inventario',
  drop:'Tirar',chat:'Chat',command:'Comando',playerlist:'Lista de jugadores',pickItem:'Elegir bloque',swapOffhand:'Cambiar de mano',screenshot:'Captura',togglePerspective:'Cámara',
  smoothCamera:'Cámara suave',fullscreen:'Pantalla completa',advancements:'Logros',socialInteractions:'Social',spectatorOutlines:'Resaltar jugadores',saveToolbarActivator:'Guardar barra',loadToolbarActivator:'Cargar barra'};
const TKEY={'left.shift':'Shift izq.','right.shift':'Shift der.','left.control':'Ctrl izq.','right.control':'Ctrl der.','left.alt':'Alt izq.','right.alt':'Alt der.',space:'Espacio',tab:'Tab',enter:'Enter',escape:'Esc'};
function teclaTxt(v){const [k,...mo]=v.split(':'),m=/^key\.(keyboard|mouse)\.(.+)$/.exec(k);if(!m)return v;
  let s=m[1]==='mouse'?({left:'Clic izq.',right:'Clic der.',middle:'Rueda'}[m[2]]||'Botón '+m[2]):TKEY[m[2]]||(m[2].startsWith('keypad.')?'Num '+m[2].slice(7):m[2].length<=3?m[2].toUpperCase():m[2].replace(/\./g,' '));
  return mo.length&&mo[0]!=='NONE'?`${mo[0][0]+mo[0].slice(1).toLowerCase()} + ${s}`:s}
function teclasDe(texto,D){const mods=[...D.mods,...otraMitad(D).mods],out=[];
  for(const l of texto.split(/\r?\n/)){const m=/^key_([^:]+):(.+)$/.exec(l.trim());if(!m||/unknown$/.test(m[2].split(':')[0]))continue;const o=m[1];
    const v=/^key\.(hotbar\.(\d)|[A-Za-z]+)$/.exec(o);
    if(v){out.push({o,id:'minecraft',n:v[2]?`Lugar ${v[2]}`:TVAN[v[1]]||v[1],k:teclaTxt(m[2])});continue}
    // de quién es: el mod del pack cuyo id aparece en el nombre de la tecla (el más largo gana)
    const c=o.toLowerCase().replace(/[^a-z0-9]/g,'');let id=null,L=0;
    for(const x of mods)for(const w of [x.replace(/-/g,''),x.split('-')[0],x.split('-').slice(1).join('')])if(w.length>=4&&c.includes(w)&&w.length>L){id=x;L=w.length}
    const p=o.replace(/^key\./,'').split('.'),n=(p.length>1?p.slice(1):p).join(' ').replace(/[_]/g,' ');
    out.push({o,id:id||p[0],n,k:teclaTxt(m[2])})}
  return out}
keyConf=function(D){const H=D.half,R=H&&H.keys.real;if(!R)return{L:[],all:[],bad:[]};const fix=H.keys.fix||{};
  const all=R.map(x=>[x.id,x.n,fix[x.id+':'+x.n]||x.k]),by={};for(const k of all)(by[k[2]]=by[k[2]]||[]).push(k);
  const bad=Object.values(by).filter(g=>new Set(g.map(x=>x[0])).size>1);
  return{L:all.filter(x=>x[0]!=='minecraft'||bad.some(g=>g.includes(x))),all,bad}};

/* misiones: Odyssey Quests (Heracles) las guarda en config/heracles; los capítulos son sus grupos */
function capitulos(L){const gs=[],n={};const g=L.find(x=>/heracles\/groups\.txt$/.test(x.ruta));
  if(g)for(const l of g.texto.split(/\r?\n/)){const s=l.trim();if(s&&!gs.includes(s))gs.push(s)}
  for(const x of L){if(!/heracles\/quests\/.+\.json$/.test(x.ruta))continue;let q;try{q=JSON.parse(x.texto.replace(/^﻿/,''))}catch(e){continue}
    for(const k of Object.keys((q.display||{}).groups||{})){n[k]=(n[k]||0)+1;if(!gs.includes(k))gs.push(k)}}
  return gs.map(name=>({name,ic:'odyssey-quests',n:n[name]||0}))}
// después de cada prueba: las teclas que quedaron y, si hay misiones, lo que armaste
async function leerPrueba(D){const id=D.prueba,H=halfOf(D);if(!id)return null;
  try{const [o]=await TH.invoke('casa_textos',{id,ruta:'options.txt'});if(o)H.keys.real=teclasDe(o.texto,D)}catch(e){}
  if(!H.quests.on)return null;
  try{const L=await TH.invoke('casa_textos',{id,ruta:'config/heracles'});if(!L.length)return null;
    H.quests.files=L.map(x=>({ruta:x.ruta,texto:x.texto}));H.quests.ch=capitulos(L);H.quests.when='el '+new Date().toLocaleDateString('es-AR',{day:'numeric',month:'long'});return H.quests.ch}catch(e){return null}}

/* recetas y mundo: un script de KubeJS que se carga con el mundo */
function kubeRecetas(D){if(!halfOf(D).recipes.expert)return '';
  const P=['create','immersiveengineering'].find(x=>D.mods.includes(x)),T=P?D.mods.filter(x=>x!==P&&ALL[x]&&ALL[x].cat==='Tecnología'):[];let s='';
  if(T.length)s+=`  // las máquinas de ${T.map(x=>ALL[x].n).join(', ')} piden placas de hierro: las hace ${ALL[P].n}\n  event.replaceInput(${JSON.stringify(T.flatMap(x=>modids(x).map(mod=>({mod,type:'minecraft:crafting_shaped'}))))}, 'minecraft:iron_ingot', '#c:plates/iron')\n`;
  s+='  // lo de diamante se hace mejorando lo de hierro, con los mismos diamantes\n';
  for(const [p,n] of Object.entries({pickaxe:3,axe:3,shovel:1,hoe:2,sword:2,helmet:5,chestplate:8,leggings:7,boots:4}))
    s+=`  event.remove({ output: 'minecraft:diamond_${p}', type: 'minecraft:crafting_shaped' })\n  event.shapeless('minecraft:diamond_${p}', ['minecraft:iron_${p}'${", 'minecraft:diamond'".repeat(n)}])\n`;
  return s}
const DIFMC={paz:'peaceful',facil:'easy',normal:'normal',dificil:'hard'};
function kubeMundo(D){const w=halfOf(D).world,r=w.rules,c=[];
  if(r.keepInv)c.push('gamerule keepInventory true');if(!r.daylight)c.push('gamerule doDaylightCycle false');if(!r.weather)c.push('gamerule doWeatherCycle false');
  if(!r.mobs)c.push('gamerule doMobSpawning false');if(!r.fire)c.push('gamerule doFireTick false');if(w.spawn==='juntos')c.push('gamerule spawnRadius 0');
  if(w.dif!=='normal')c.push('difficulty '+DIFMC[w.dif]);
  return c.length?`ServerEvents.loaded(event => {\n  const s = event.server\n  // una sola vez por mundo: después lo cambiás como siempre\n  if (s.persistentData.getBoolean('treehouse_mundo')) return\n  s.persistentData.putBoolean('treehouse_mundo', true)\n${c.map(x=>`  s.runCommandSilent('${x}')`).join('\n')}\n})\n`:''}

function otraMitad(D){const H=halfOf(D),mods=[],otros=[],textos=[],L=H.look,C=H.cfg.vals,has=x=>D.mods.includes(x),cv=(m,j)=>C[m+':'+j];
  const lo=ldr(D.ver).toLowerCase(),irisId=lo==='forge'?'oculus':'iris';
  const t=(ruta,texto,lado='ambos')=>textos.push({ruta,texto,lado});
  // misiones
  if(H.quests.on){mods.push('odyssey-quests');for(const f of H.quests.files||[])t(f.ruta,f.texto)}
  // unificar: Almost Unified, con el orden de quién gana
  const U=uniOf(D);
  if(U.n){mods.push('almostunified');
    const pri=[...new Set(['minecraft','kubejs',...U.order.flatMap(modids),...D.mods.filter(x=>ALL[x]&&ALL[x].cat==='Tecnología').flatMap(modids)])];
    t('config/almostunified/unification/materials.json',JSON.stringify({mod_priorities:pri,loot_unification:true},null,2)+'\n');
    t('config/almostunified/startup.json',JSON.stringify({world_gen_unification:true},null,2)+'\n')}
  // recetas expertas y reglas del mundo
  let js='';const kr=kubeRecetas(D),km=kubeMundo(D);
  if(kr)js+=`ServerEvents.recipes(event => {\n${kr}})\n`;if(km)js+=(js?'\n':'')+km;
  if(js){mods.push('kubejs');t('kubejs/server_scripts/treehouse.js','// Lo armó el taller de Treehouse\n'+js)}
  // el server: terreno, semilla, dificultad y si se pegan
  const w=H.world,LT={grande:'minecraft\\:large_biomes',amplificado:'minecraft\\:amplified',plano:'minecraft\\:flat'};
  t('server.properties',`difficulty=${DIFMC[w.dif]||'normal'}\npvp=${w.rules.pvp!==false}\n${LT[w.preset]?`level-type=${LT[w.preset]}\n`:''}${String(w.seed||'').trim()?`level-seed=${String(w.seed).trim()}\n`:''}`,'servidor');
  // ajustes de cada mod, solo los que tocaste
  if(has('simple-voice-chat')){const a=cv('simple-voice-chat',0),b=cv('simple-voice-chat',1);
    if(a!=null)t('config/voicechat/voicechat-client.properties',`microphone_activation_type=${a?'VOICE':'PTT'}\n`,'cliente');
    if(b!=null)t('config/voicechat/voicechat-server.properties',`max_voice_distance=${(+b).toFixed(1)}\n`)}
  if(has('create')&&cv('create',0)!=null)t('defaultconfigs/create-server.toml',`[kinetics.contraptions]\nmaxBlocksMoved = ${cv('create',0)|0}\n`);
  // look: texturas y shaders a su carpeta
  for(const n of L.tex)otros.push({slug:TEXSLUG[n],carpeta:'resourcepacks',nombre:n});
  if(L.tex.includes('Fresh Animations'))mods.push('entity-model-features','entitytexturefeatures');
  const sh=SHADSLUG[L.shader];if(sh){otros.push({slug:sh,carpeta:'shaderpacks',nombre:L.shader});mods.push(irisId)}
  // lo que necesita el nombre de los archivos que bajó: options.txt y qué shader prende Iris
  const tras=arch=>{const T=[],o=[];
    const rp=TEXS.map(x=>x[0]).filter(n=>L.tex.includes(n)).reverse().map(n=>arch.find(a=>a.carpeta==='resourcepacks'&&a.slug===TEXSLUG[n])).filter(Boolean);
    if(rp.length)o.push('resourcePacks:'+JSON.stringify(['vanilla',lo==='fabric'||lo==='quilt'?'fabric':'mod_resources',...rp.map(a=>'file/'+a.archivo)]));
    for(const m of ['sodium','embeddium'])if(has(m)){const a=cv(m,0),b=cv(m,1);if(a!=null)o.push('renderDistance:'+(a|0));if(b!=null)o.push(`renderClouds:"${b?'true':'false'}"`);break}
    for(const x of H.keys.real||[]){const f=H.keys.fix[x.id+':'+x.n];if(f)o.push(`key_${x.o}:key.keyboard.${String(f).toLowerCase()}`)}
    // sin "version:" Minecraft lo toma como de 1.12, rompe al convertir las teclas y tira todo el archivo;
    // una versión de datos más nueva que la del juego no convierte nada
    if(o.length)T.push({ruta:'options.txt',texto:'version:'+(DATAVER[mcv(D.ver)]||4600)+'\n'+o.join('\n')+'\n',lado:'cliente'});
    const s=sh&&arch.find(a=>a.carpeta==='shaderpacks');if(s)T.push({ruta:`config/${irisId}.properties`,texto:`enableShaders=true\nshaderPack=${s.archivo}\n`,lado:'cliente'});
    return T};
  return{mods:[...new Set(mods)].filter(x=>!has(x)),otros,textos,tras}}

// versión de datos de cada Minecraft (la primera línea del options.txt)
const DATAVER={'1.16.5':2586,'1.18.2':2975,'1.19.2':3120,'1.19.4':3337,'1.20.1':3465,'1.20.2':3578,'1.20.4':3700,'1.20.6':3839,'1.21':3953,'1.21.1':3955,'1.21.3':4082,'1.21.4':4189,'1.21.5':4325};

// un pack de la mesa, resuelto por Modrinth para su loader y versión, con su otra mitad
const resolverPack=async D=>{const M=otraMitad(D),van=ldr(D.ver)==='Vanilla';
  const r=await TH.invoke('pack_resolver',{mods:[...D.mods,...M.mods],otros:M.otros,cargador:ldr(D.ver).toLowerCase(),minecraft:mcv(D.ver),fijas:(D.fijas||{})[D.ver]||{}});
  r.textos=van?[]:[...M.textos,...M.tras(r.archivos||[])];return r};
async function casaDePack(D){if(!D.mods.length&&ldr(D.ver)!=='Vanilla'){toast('El pack está vacío.');return}
  const free=libre();closePanel();goForest();
  const abrir=()=>openBuild(free,{pack:{name:D.name,mods:D.mods.length,crear:async nombre=>{const r=await resolverPack(D);
      if(r.faltan&&r.faltan.length&&ldr(D.ver)!=='Vanilla')toast(`Quedan afuera ${r.faltan.length}: ${r.faltan.slice(0,3).map(f=>f.nombre||f.mod).join(', ')} (no hay para ${D.ver}).`,6000);
      return TH.invoke('pack_casa',{nombre,cargador:ldr(D.ver).toLowerCase(),minecraft:mcv(D.ver),archivos:r.archivos,reusar:null,prueba:false,textos:r.textos})},
    listo:c=>toast(`${nombreDe(c)} ya está en el bosque.`)}});
  if(free>=0)setTimeout(()=>{focusTree(free);setTimeout(abrir,900)},700);else setTimeout(abrir,500)}
async function exportarPack(D){if(ldr(D.ver)==='Vanilla'){toast('Un .mrpack sin loader no tiene sentido: elegí uno arriba.');return}if(!D.mods.length){toast('El pack está vacío.');return}
  toast(`Armando ${D.name}.mrpack…`);try{const r=await resolverPack(D);const p=await TH.invoke('pack_exportar',{nombre:D.name,cargador:ldr(D.ver).toLowerCase(),minecraft:mcv(D.ver),archivos:r.archivos,textos:r.textos});
    toast(`Listo: ${String(p).split(/[\\/]/).pop()} quedó en el escritorio, con la otra mitad adentro.${r.faltan.length?` Sin ${r.faltan.map(f=>f.nombre||f.mod).slice(0,3).join(', ')}: no ${r.faltan.length>1?'existen':'existe'} para ${D.ver}.`:''}`,7000)}catch(e){toast(String(e),6000)}}

/* ---- "como algún pack": además de los de la foto, cualquier modpack de Modrinth que haya para la versión ----
   Al elegirlo se lee qué mods trae de su versión (sin bajar el pack) y queda guardado para la próxima. */
const PKV={};
const packsMas=()=>{try{return JSON.parse(localStorage.getItem('th-packs-mas')||'[]')}catch(e){return []}};
function packsVivos(q,ver,listo){const k=mkey(q)+'|'+ver;let c=PKV[k];
  if(!c){const P=PKV._p;if(P&&PKV[P]&&!PKV[P].ido)delete PKV[P];clearTimeout(PKV._t);PKV._p=k;c=PKV[k]={busy:true,L:[]};
    PKV._t=setTimeout(async()=>{c.ido=true;try{const [L,v]=ver.split(' ');
        const r=await MR(`/search?query=${encodeURIComponent(q)}&limit=10&index=relevance&facets=${encodeURIComponent(JSON.stringify([['project_type:modpack'],[`categories:${L.toLowerCase()}`],[`versions:${v}`]]))}`);
        c.L=((r&&r.hits)||[]).map(h=>({slug:h.slug,n:h.title,dl:h.downloads||0}))}catch(e){c.err=String(e)}
      c.busy=false;listo()},350)}
  const L=c.L.filter(v=>!PACKS.some(p=>p.slug===v.slug)).map(v=>Object.assign({},v,{trae:PKV.trae===v.slug}));L.busy=c.busy;return L}
async function packDeModrinth(slug,ver,listo){const [L,v]=ver.split(' '),l=L.toLowerCase();PKV.trae=slug;listo();
  try{const vs=await MR(`/project/${encodeURIComponent(slug)}/version?loaders=${encodeURIComponent(JSON.stringify([l]))}&game_versions=${encodeURIComponent(JSON.stringify([v]))}`);
    const x=Array.isArray(vs)&&vs[0];if(!x)return null;
    const pids=[...new Set((x.dependencies||[]).map(d=>d.project_id).filter(Boolean))],por={};if(!pids.length)return null;
    for(const m of Object.values(ALL))if(m.pid)por[m.pid]=m.id;
    const faltan=pids.filter(p=>!por[p]);
    for(let i=0;i<faltan.length;i+=100){await sleep(200);for(const o of await MR(`/projects?ids=${encodeURIComponent(JSON.stringify(faltan.slice(i,i+100)))}`)||[])if(o.project_type==='mod'){const m=registrar(o);if(m)por[o.id]=m.id}}
    const pr=await MR(`/project/${encodeURIComponent(slug)}`),mods=pids.map(p=>por[p]).filter(Boolean);if(!mods.length)return null;
    const P={n:pr.title||slug,slug,dl:pr.downloads||0,es:[...(pr.categories||[]),...(pr.additional_categories||[])].filter(c=>ESTILOS.some(e=>e[0]===c)),mods,total:mods.length};
    const k=PACKS.length;PACKS.push(Object.assign({k},P));tagTemas();
    try{localStorage.setItem('th-packs-mas',JSON.stringify([...packsMas().filter(o=>!(o.slug===slug&&o.ver===ver)),Object.assign({ver},P)].slice(-30)))}catch(e){}
    return k}catch(e){return null}finally{PKV.trae=null;listo()}}

/* ---- add-ons en Descubrir: los que tienen como dependencia al mod que elegís ----
   Modrinth no dice quién depende de un mod: busco por su nombre (ya filtrado por loader y versión, hasta 3 páginas)
   y pido las versiones de lo que salió para quedarme con los que lo piden de verdad. Se suma lo que la foto ya sabe. */
const ADDV={};
function addonsVivo(id,D,foto,redraw){const ver=D?D.ver:mesa.vf&&mesa.vf!=='all'?mesa.vf:'NeoForge 1.21.1',k=id+'|'+ver;
  if(!ADDV[k]&&ldr(ver)!=='Vanilla'){ADDV[k]={busy:true,ids:[]};
    const listo=()=>{const q=document.getElementById('daq');if(!q||descu.tab!=='add'||descu.addOf!==id)return;
      const f=document.activeElement===q?q.selectionStart:null;redraw();const n=document.getElementById('daq');if(f!=null&&n){n.focus();n.setSelectionRange(f,f)}};
    buscarAddons(id,ver,ADDV[k]).then(()=>{ADDV[k].busy=false;listo()},e=>{ADDV[k]={err:String(e),ids:[]};setTimeout(()=>{if(ADDV[k]&&ADDV[k].err)delete ADDV[k]},60000);listo()})}
  const C=ADDV[k]||{ids:[]},L=foto(id);
  for(const x of C.ids){const m=ALL[x];if(m&&!L.includes(m))L.push(m)}
  L.sort((a,b)=>(b.dlRaw||0)-(a.dlRaw||0)||(b.dl||0)-(a.dl||0));L.busy=!!C.busy;L.vivo=true;return L}
async function buscarAddons(id,ver,C){const m=ALL[id];
  if(!m.pid){const p=await MR(`/project/${encodeURIComponent(id)}`);if(p)registrar(p)}
  const pid=m.pid;if(!pid)return;const [Lr,v]=ver.split(' '),ld=Lr.toLowerCase(),dudas=[];
  const pide=V=>(V.dependencies||[]).some(d=>d.project_id===pid&&d.dependency_type==='required');
  const sumar=h=>{const x=registrar(h);if(x&&x.id!==id&&!C.ids.includes(x.id))C.ids.push(x.id)};
  for(let pg=0;pg<3;pg++){const r=await MR(`/search?query=${encodeURIComponent(m.n)}&limit=100&offset=${pg*100}&index=relevance&facets=${facetas(ver)}`);
    const hs=((r&&r.hits)||[]).filter(h=>h.project_id!==pid&&h.slug!==id),vids=hs.map(h=>h.latest_version).filter(Boolean),V={};
    if(vids.length){await sleep(250);for(const x of await MR(`/versions?ids=${encodeURIComponent(JSON.stringify(vids))}`)||[])V[x.id]=x}
    for(const h of hs){const x=V[h.latest_version];if(!x)continue;
      if(x.loaders.includes(ld)&&x.game_versions.includes(v)){if(pide(x))sumar(h)}
      // la última versión es de otro loader o versión: la dependencia puede ser otro proyecto (Create Fabric), se mira la que va
      else dudas.push(h)}
    if(!r||!r.hits||r.hits.length<100||(pg+1)*100>=(r.total_hits||0))break;await sleep(250)}
  for(const h of dudas.slice(0,12)){await sleep(200);
    try{const L=await MR(`/project/${h.project_id}/version?loaders=${encodeURIComponent(JSON.stringify([ld]))}&game_versions=${encodeURIComponent(JSON.stringify([v]))}`);
      if(Array.isArray(L)&&L[0]&&pide(L[0]))sumar(h)}catch(e){}}}

/* ---- lo que encontró el arreglador en la casa de prueba vuelve al pack de la mesa ---- */
async function aplicarArreglo(D,A,arch){const por=new Map((arch||[]).map(a=>[a.archivo,a])),ag=A.agregar||[],o={fuera:[],otro:[],cambio:[],suma:[],nombrados:A.nombrados||[]};
  for(const f of A.sacar||[]){const a=por.get(f),n=a?a.nombre:f.replace(/\.jar$/,'');
    // otra versión del mismo mod: queda fija en el pack (para esa versión de Minecraft), así la próxima no vuelve a bajar la que rompe
    const re=ag.find(x=>x.reemplaza===f);if(re){const v=(/\/versions\/([^/]+)\//.exec(re.url||'')||[])[1];
      if(a&&v){const F=D.fijas=D.fijas||{};(F[D.ver]=F[D.ver]||{})[a.slug]=v}o.cambio.push(`${n} → ${String(re.archivo||'').replace(/\.jar$/,'')}`);continue}
    const k=a?D.mods.findIndex(x=>x===a.slug||x===a.proyecto):-1;if(k>=0){D.mods.splice(k,1);o.fuera.push(n)}else o.otro.push(n)}
  // el arreglador da la url de Modrinth (id del proyecto); en el taller todo va por slug
  const pid=ag.map(x=>(/\/data\/([^/]+)\//.exec(x.url||'')||[])[1]).filter(Boolean),sl={};
  for(const a of arch||[])if(a.proyecto)sl[a.proyecto]=a.slug;
  const faltan=pid.filter(i=>!sl[i]);if(faltan.length)try{const r=await MR(`/projects?ids=${encodeURIComponent(JSON.stringify(faltan))}`);for(const p of r||[])sl[p.id]=p.slug;await proyectos(faltan.map(i=>sl[i]).filter(Boolean))}catch(e){}
  const slugDe=id=>sl[id]||id;
  for(const x of ag)if(!x.reemplaza){const m=/\/data\/([^/]+)\//.exec(x.url||'');if(!m)continue;const s=slugDe(m[1]);if(D.mods.includes(s))continue;
    asegurar(s);if(ALL[s].n===s)ALL[s].n=String(x.archivo||s).replace(/\.jar$/,'');D.mods.push(s);o.suma.push(ALL[s].n)}
  return o}
function arreglado(o){const r=[];
  if(o.fuera.length)r.push(['ok',`Saqué del pack ${o.fuera.map(esc).join(', ')}: ${o.fuera.length>1?'eran los que rompían':'era el que rompía'} el juego.`]);
  if(o.suma.length)r.push(['ok',`Le sumé ${o.suma.map(esc).join(', ')}, que faltaba${o.suma.length>1?'n':''}.`]);
  if(o.otro.length)r.push(['bad',`${o.otro.map(esc).join(', ')} lo trae otro mod del pack: en la prueba quedó afuera, pero vuelve si no sacás el que lo pide.`]);
  if(o.cambio.length)r.push(['ok',`Cambié ${o.cambio.map(esc).join(', ')}: con la última no abría. El pack queda con esa versión.`]);
  if(!r.length&&o.nombrados.length)r.push(['bad',`No lo pude reducir a un mod. El error nombra a ${o.nombrados.slice(0,4).map(esc).join(', ')}.`]);
  return r}

/* ---- probar: arma una casa de prueba con el pack y abre el juego de verdad ---- */
runTest=async function(el,D,rerender,modo){if(D.testing)return;D.testing=true;D.tOff=[];
  const mis=modo==='misiones',Q=halfOf(D).quests;if(mis){Q.busy=true;rerender()}
  const PH=['Antes de abrir','Armando la prueba','Jugando'];
  // si no cambió nada no se redibuja: rehacerlo cada 600 ms hacía parpadear el cartel de sí/no y se perdían los clics
  const put=h=>{const igual=D.testHtml===h;D.testHtml=h;const t=el.querySelector('#test');if(t&&mesa.drafts[mesa.draft]===D&&!(igual&&t.firstChild))t.innerHTML=h};
  const box=(ph,body,sub='')=>`<div class="tbox"><div class="th"><b>Probando ${esc(D.name)}</b><span>${sub}</span></div><div class="tph">${PH.map((p,j)=>`<i class="${j<ph?'ok':j===ph?'now':''}">${p}</i>`).join('')}</div>${body}</div>`;
  const li=r=>r.map(([c,t])=>`<li class="${c}">${t}</li>`).join('');
  const again='<div class="row tq"><button class="btn" data-tst="again">Probar de nuevo</button></div>';
  const end=(h,ok)=>{D.testing=false;Q.busy=false;D.testSig=D.mods.join();put(h);if(ok!=null)(D.tests=D.tests||[]).push({ok,cuando:Date.now()})};
  let wait=null;const ask=()=>new Promise(r=>wait=r);
  if(el.__tclick)el.removeEventListener('click',el.__tclick);
  el.__tclick=e=>{const b=e.target.closest('[data-tst]');if(!b)return;const v=b.dataset.tst;if(wait){const w=wait;wait=null;w(v)}else if(v==='again')runTest(el,mesa.drafts[mesa.draft],rerender)};
  el.addEventListener('click',el.__tclick);
  const live=()=>mesa.drafts.includes(D);
  const rows=[];const show=extra=>put(box(0,`<ul class="tck">${li(rows)}</ul>${extra||''}`,'sin abrir el juego'));
  let r;
  for(;;){rows.push(['now',`Busco en Modrinth cada mod para ${esc(D.ver)}`]);show();
    try{r=await resolverPack(D)}catch(e){rows[rows.length-1]=['bad',`Modrinth no contestó: ${esc(String(e))}`];end(box(0,`<ul class="tck">${li(rows)}</ul>${again}`),null);return}
    if(!live()){D.testing=false;return}rows.pop();
    if(r.peleas&&r.peleas.length){const [a,b]=r.peleas[0];rows.push(['bad',`${esc(a)} y ${esc(b)} no van juntos: lo dice el mismo ${esc(a)} en Modrinth.`]);
      show(`<div class="row tq"><button class="btn" data-tst="k0">Dejar ${esc(a)}</button><button class="btn" data-tst="k1">Dejar ${esc(b)}</button><button class="x" data-tst="stop">No probar</button></div>`);
      const q=await ask();if(q==='stop'||!live()){end('',null);if(live())rerender();return}
      const fuera=q==='k0'?b:a,id=D.mods.find(x=>ALL[x]&&ALL[x].n===fuera);
      // si no está en la lista, lo trae otro mod o la otra mitad: sacarlo de acá no alcanza
      if(!id){rows[rows.length-1]=['bad',`${esc(fuera)} no está en tu lista: lo pide otro mod o la otra mitad (shaders, misiones). Sacá eso y probá de nuevo.`];end(box(0,`<ul class="tck">${li(rows)}</ul>${again}`),null);rerender();return}
      D.mods=D.mods.filter(x=>x!==id);rows[rows.length-1]=['ok',`Saqué ${esc(fuera)}.`];rerender();continue}
    break}
  const faltan=ldr(D.ver)==='Vanilla'?[]:r.faltan||[];
  rows.push([faltan.length?'bad':'ok',faltan.length?`${faltan.map(f=>esc(f.nombre||f.mod)).join(', ')}: ${faltan.length>1?'quedan':'queda'} afuera (${esc(faltan[0].porque)}).`:ldr(D.ver)==='Vanilla'?'Minecraft sin mods.':`Los ${r.archivos.length-(r.sumados||[]).length} tienen versión para ${esc(D.ver)}.`]);
  if(r.sumados&&r.sumados.length)rows.push(['ok',r.sumados.slice(0,4).map(s=>`Sumo ${esc(s.nombre)}: lo pide ${esc(s.por)}.`).join(' ')+(r.sumados.length>4?` Y ${r.sumados.length-4} más.`:'')]);
  const ram=REAL.ram||DEV.ram,st=packStats(D);rows.push([st.ram>ram-2?'bad':'ok',`${r.archivos.length} archivos, ${Math.round(r.mb||0)} MB. Pide unos ${st.ram} GB de RAM y esta compu tiene ${ram}.`]);
  show();await sleep(400);if(!live()){D.testing=false;return}
  // 2 · la casa de prueba: la misma cada vez, así no baja todo de nuevo
  const baja={n:0,total:r.archivos.length,a:''};let un=null;try{un=await THEV.listen('bajando',e=>{const p=e.payload;Object.assign(baja,{n:p.n,total:p.total,a:p.archivo});
    put(box(1,`<div class="th-bar"><i style="width:${(p.n/Math.max(1,p.total)*100).toFixed(1)}%"></i></div><p class="tiny">${esc(p.archivo)} · ${p.n} de ${p.total}</p>`,'bajando los mods'))})}catch(e){}
  put(box(1,'<p class="tiny">Preparando la carpeta de prueba…</p>','bajando los mods'));
  let c;try{c=await TH.invoke('pack_casa',{nombre:`Prueba: ${D.name}`,cargador:ldr(D.ver).toLowerCase(),minecraft:mcv(D.ver),archivos:r.archivos,reusar:D.prueba||null,prueba:true,textos:r.textos})}
  catch(e){if(un)un();end(box(1,`<div class="tres bad"><b>No pude armar la prueba</b><p>${esc(String(e))}</p></div>${again}`),null);return}
  if(un)un();D.prueba=c.id;if(!live()){D.testing=false;return}
  // Modrinth no siempre anota lo que un mod exige (tectonic pide lithostitched y no lo dice): se lee de los jars ya bajados
  put(box(1,'<p class="tiny">Reviso lo que cada mod exige por dentro…</p>','bajando los mods'));const rev=[];
  try{const v=await TH.invoke('pack_revisar',{casa:c.id,cargador:ldr(D.ver).toLowerCase(),minecraft:mcv(D.ver),archivos:r.archivos});
    for(const a of v.sumados||[]){r.archivos.push(a);asegurar(a.slug);if(ALL[a.slug].n===a.slug)ALL[a.slug].n=a.nombre;if(!D.mods.includes(a.slug)){D.mods.push(a.slug);(D.why=D.why||{})[a.slug]=`lo pide ${a.por}`}}
    for(const x of v.sacados||[]){const k=D.mods.findIndex(m=>m===x.slug||m===x.proyecto);if(k>=0)D.mods.splice(k,1);r.archivos=r.archivos.filter(a=>a.archivo!==x.archivo)}
    if(v.sumados&&v.sumados.length)rev.push(['ok',`Le sumé ${v.sumados.map(a=>`${esc(a.nombre)} (lo pide ${esc(a.por)})`).join(', ')}: Modrinth no lo anota, pero el mod lo exige.`]);
    if(v.sacados&&v.sacados.length)rev.push(['bad',`Saqué ${v.sacados.map(x=>`${esc(x.nombre)} (pide ${esc(x.falta)}, que no está en Modrinth para ${esc(D.ver)})`).join(', ')}: sin eso el juego no abre.`]);
    if(rev.length)rerender()}catch(e){}
  if(!live()){D.testing=false;return}
  // 3 · el juego de verdad: lo jugás y lo cerrás; si se cae, queda el registro
  const id=c.id;RUN[id]=nuevoRun('jugar');try{await TH.invoke('motor_correr',{casa:id,accion:'jugar'})}catch(e){RUN[id].activo=false;RUN[id].codigo=-1;RUN[id].log.push({t:'falla',m:String(e)})}
  const t0=Date.now();let jugo=false,arr=null;
  for(;;){const R=RUN[id];if(!R)break;if(R.jugando)jugo=true;
    if(R.arreglo&&!arr){arr=await aplicarArreglo(D,R.arreglo,r.archivos);rerender()}
    const P=R.pasos.slice(-4),lg=R.log.filter(x=>['aviso','falla'].includes(x.t)).slice(-2);
    let body=`<div class="steps">${P.map((p,k)=>`<div class="stp ${k<P.length-1||!R.activo?'ok':'now'}"><i></i>${esc(p)}</div>`).join('')||'<div class="stp now"><i></i>Arrancando</div>'}</div>`;
    if(R.prog&&R.activo){const p=R.prog,f=p.bytesTotal>0?p.bytes/p.bytesTotal:(p.total?p.n/p.total:0);body+=`<div class="th-bar"><i style="width:${(Math.min(1,f)*100).toFixed(1)}%"></i></div>`}
    if(rev.length)body+=`<ul class="tck">${li(rev)}</ul>`;
    if(lg.length)body+=`<div class="th-log">${lg.map(x=>`<p class="${x.t}">${esc(x.m)}</p>`).join('')}</div>`;
    if(R.preg){const p=R.preg;body+=`<div class="confirm"><p class="lead" style="margin:6px 0 10px">${esc(p.m||'¿Seguimos?')}</p>${p.t==='pregunta'?`<div class="row">${p.botones.map((b,k)=>`<button class="btn" data-tst="r${k}">${esc(b==='Si'?'Sí':b)}</button>`).join('')}</div>`:'<div class="row"><button class="btn" data-tst="r">Seguir</button></div>'}</div>`}
    if(mis&&R.jugando)body+=`<div class="th-log"><p>Creá un mundo con trucos activados y apretá <b>U</b>: con trucos, las misiones se editan ahí mismo. Cuando cierres Minecraft, las guardo en el pack.</p></div>`;
    if(!R.activo){const ok=R.codigo===0&&jugo,min=Math.max(1,Math.round((Date.now()-t0)/60000));
      // lo que quedó en la prueba: las teclas de verdad y las misiones que armaste
      const ch=jugo?await leerPrueba(D):null,nq=ch?ch.reduce((a,c)=>a+c.n,0):0;
      if(mis)toast(ch&&nq?`Guardé ${ch.length} ${ch.length>1?'capítulos':'capítulo'} y ${nq} misiones en el pack.`:'No encontré misiones guardadas en la prueba.',5000);
      const ar=(rev.length?`<ul class="tck">${li(rev)}</ul>`:'')+(arr?`<ul class="tck">${li(arreglado(arr))}</ul>`:'')+(mis&&ch&&nq?`<ul class="tck"><li class="ok">Guardé ${nq} misiones en ${ch.length} ${ch.length>1?'capítulos':'capítulo'}: viajan con el pack.</li></ul>`:'');
      if(jugo)rerender();
      end(box(2,ok?`<div class="tres ok"><b>Anduvo</b><p>Abrió y lo cerraste vos, sin errores (${min} min). Quedó anotado en el pack.</p></div>${ar}${again}`
        :`<div class="tres bad"><b>${jugo?'Se cerró con un error':'No llegó a abrir'}</b><p>${esc(SALIDA[R.codigo]||(lg.length?lg[lg.length-1].m:'El registro completo quedó en la carpeta de la prueba.'))}</p></div>${ar}<div class="row tq"><button class="btn" data-tst="reg">Ver el registro</button><button class="btn" data-tst="again">Probar de nuevo</button></div>`,ok?'anduvo':'falló'),ok);
      if(!ok){const q=await new Promise(res=>{wait=res});if(q==='reg'){const cf=await TH.invoke('casa_config',{id}).catch(()=>null);if(cf)TH.invoke('abrir_carpeta',{ruta:cf.carpeta})}else if(q==='again')runTest(el,D,rerender)}
      return}
    put(box(R.jugando?2:1,body,R.jugando?'lo estás jugando: cerralo cuando quieras':'abriendo Minecraft'));
    const q=await Promise.race([sleep(600).then(()=>null),new Promise(res=>{wait=res})]);wait=null;
    if(q&&q[0]==='r'&&R.preg){const k=q.slice(1);R.preg=null;TH.invoke('motor_responder',{casa:id,texto:k===''?'':String(k)}).catch(e=>toast(String(e)))}}};

/* ---- el loro: Telegram de verdad ---- */
async function estadoLoro(){try{TALLER.loro=await TH.invoke('loro_estado')}catch(e){TALLER.loro=null}const L=TALLER.loro;
  loro.on=!!(L&&L.tiene&&L.emparejado&&L.andando);if(loro.on&&parrot.state==='sleep'){parrot.state='wake';parrot.t0=performance.now()}if(!loro.on)parrot.state='sleep';return L}
openLoro=function(){const el=openPanel('','','loro');let err='',busy=false,olvidar=false;
  const render=async()=>{const L=TALLER.loro||{};let s;
    if(!L.tiene){s=head('El loro duerme','lo despertás con Telegram')+`<p class="lead">Desde el celular le mandás un video de YouTube o TikTok, un link de Modrinth o el nombre de un mod, y él cuelga los mods en la pared. De los videos lee el título, la descripción y los capítulos; lo que no tiene claro te lo pregunta con botones.</p>
      <p class="tiny">Hace falta Telegram, una app de mensajes gratis como WhatsApp. Se arma una sola vez, unos 5 minutos:</p>
      <div class="tg"><div class="n"><em>1</em><div><b>Bajá Telegram al celular.</b> Está en Play Store (Android) o App Store (iPhone), se llama <i>Telegram</i> y es gratis. Abrila, poné tu número de teléfono y el código que te llega por SMS. Si ya la usás, salteá este paso.</div></div>
      <div class="n"><em>2</em><div><b>Hablale a BotFather</b>, el bot oficial de Telegram que fabrica bots. Tocá la lupa de arriba, escribí <code>BotFather</code> y elegí el que tiene la tilde azul (es <code>@BotFather</code>). Tocá <i>Iniciar</i> (o <i>Start</i>) abajo de todo.</div></div>
      <div class="n"><em>3</em><div><b>Pedile tu bot.</b> Escribile <code>/newbot</code> y mandalo. Te pregunta dos cosas, contestá cada una con un mensaje:<br>· un nombre: el que quieras, por ejemplo <code>Mi loro</code>;<br>· un usuario: sin espacios y terminado en <code>bot</code>, por ejemplo <code>loro_de_mateo_bot</code>. Si te dice que ya está usado, probá con otro.<br>Ese bot es tuyo: nadie más lo puede usar.</div></div>
      <div class="n"><em>4</em><div><b>Copiá el token.</b> BotFather te contesta un mensaje largo; adentro hay un código así: <code>123456789:AAH…</code>. Eso es el token: es como la llave del bot, no se lo pases a nadie.<br>Para pasarlo a la compu lo más fácil es abrir Telegram acá: entrá a <a href="https://web.telegram.org" target="_blank" rel="noopener">web.telegram.org</a>, te muestra un cuadrado (código QR). En el celular andá a <i>Ajustes → Dispositivos → Vincular dispositivo</i> y apuntá la cámara al cuadrado. Ahora ves los mismos chats en la compu: copiá el token del mensaje de BotFather.</div></div>
      <div class="n"><em>5</em><div><b>Pegalo acá</b> y tocá <i>Despertarlo</i>:<input class="in" id="tok" placeholder="123456789:AA…" style="margin-top:6px" autocomplete="off" spellcheck="false"></div></div>
      <div class="n"><em>6</em><div>Después te muestro un código de 6 números para mandarle a tu bot, así sabe que sos vos.</div></div></div>
      ${err?`<p class="limw">${esc(err)}</p>`:''}<div class="foot"><button class="btn lamp" id="wake" ${busy?'disabled':''}>${busy?'Despertando…':'Despertarlo'}</button></div>`}
    else if(!L.emparejado){s=head('El loro','falta que te conozca')+`<p class="lead">Último paso: abrí tu bot en Telegram${L.bot?` (<a href="https://t.me/${esc(L.bot)}" target="_blank" rel="noopener">t.me/${esc(L.bot)}</a>, o buscalo con la lupa como <b>@${esc(L.bot)}</b>)`:''}, tocá <i>Iniciar</i> y mandale este código:</p>
      <div class="dcode"><b>${esc(L.codigo||'…')}</b><button class="x" id="cpy">Copiar</button></div><p class="tiny">Cuando lo reciba, esta ventana cambia sola.</p>
      ${err?`<p class="limw">${esc(err)}</p>`:''}<div class="foot"><button class="x" id="forget">Usar otro bot</button></div>`}
    else{const traidos=wall.mods.filter(m=>m.srcRaw==='el loro').sort((a,b)=>(b.cuando||0)-(a.cuando||0)).slice(0,4);
      s=head('El loro',L.andando?'despierto':'dormido')+`<p class="lead">Hablás con ${L.bot?`<b>@${esc(L.bot)}</b>`:'tu bot'}${L.quien?` desde la cuenta de ${esc(L.quien)}`:''}. Mientras Treehouse esté abierto, lo que le mandes llega al toque; si estuvo cerrado, Telegram guarda los mensajes 24 horas.</p>
      ${traidos.map(m=>`<div class="fix"><b>${esc(cuando(m.cuando))}</b>Colgó ${esc(m.n)}.</div>`).join('')}
      ${TALLER.revisar.length?`<div class="fix"><b>Cofre</b>${TALLER.revisar.length===1?'Hay una cosa':`Hay ${TALLER.revisar.length} cosas`} por revisar en la pared.</div>`:''}
      ${!traidos.length&&!TALLER.revisar.length?'<p class="tiny">Todavía no te trajo nada. Probá mandándole un link de modrinth.com/mod/…</p>':''}
      ${err?`<p class="limw">${esc(err)}</p>`:''}
      ${olvidar?`<div class="confirm"><b>¿Olvidar el bot?</b><p class="lead" style="margin:6px 0 10px">El loro deja de escuchar. Lo que ya colgó queda en la pared.</p><div class="row"><button class="btn" id="fy">Sí, olvidarlo</button><button class="x" id="fn">No</button></div></div>`
        :`<div class="foot"><button class="x" id="again">Emparejar otro celular</button><button class="x" id="forget">Olvidar el bot</button></div>`}`}
    el.innerHTML=s;el.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>closePanel());
    const on=(q,fn)=>{const b=el.querySelector(q);if(b)b.onclick=fn};
    on('#wake',async()=>{const t=el.querySelector('#tok').value.trim();if(!t){err='Pegá el token que te dio @BotFather.';render();return}busy=true;err='';render();
      try{TALLER.loro=await TH.invoke('loro_token',{token:t});await estadoLoro()}catch(e){err=String(e)}busy=false;render()});
    on('#cpy',()=>copiar(String(L.codigo||''),'Código copiado.'));
    on('#again',async()=>{try{TALLER.loro=await TH.invoke('loro_emparejar_otra_vez')}catch(e){err=String(e)}await estadoLoro();render()});
    on('#forget',()=>{if(!L.emparejado){TH.invoke('loro_olvidar').then(estadoLoro,e=>{err=String(e)}).then(render);return}olvidar=true;render()});
    on('#fn',()=>{olvidar=false;render()});
    on('#fy',async()=>{olvidar=false;try{await TH.invoke('loro_olvidar')}catch(e){err=String(e)}await estadoLoro();render();toast('El loro se durmió. Lo de la pared queda.')})};
  TALLER.loroRender=()=>{if(panel===el)render()};
  estadoLoro().then(render);render()};
THEV.listen('loro',e=>{const d=e.payload||{};if(d.error){toast(d.error,6000)}
  if(d.emparejado)toast(`El loro ya te conoce${d.quien?`, ${d.quien}`:''}. Mandale un link de Modrinth.`,5000);
  estadoLoro().then(()=>{if(TALLER.loroRender)TALLER.loroRender()})});
THEV.listen('pared',e=>{const d=e.payload||{};
  if(d.nuevo){parrot.state='fly';parrot.t0=performance.now();setTimeout(()=>{const m=colgarEnPared(d.nuevo,true);if(m){toast(`El loro colgó ${m.n} en la pared.`,4600);armarLoro();avisarDatos();if(panel&&view.sub==='pared')openPared()}},RM?100:3400)}
  if(d.video)leerRevisar().then(()=>{armarLoro();avisarDatos();if(TALLER.loroRender)TALLER.loroRender()});
  if(d.revisar)leerRevisar().then(()=>{armarLoro();avisarDatos();toast('El loro dejó algo en el cofre por revisar.');if(panel&&view.sub==='pared')openPared(true);if(TALLER.loroRender)TALLER.loroRender()})});

// los links a páginas de afuera se abren en el navegador
document.addEventListener('click',e=>{const a=e.target.closest&&e.target.closest('a[target="_blank"]');if(!a)return;e.preventDefault();const u=a.getAttribute('href');if(/^https:\/\//.test(u))TH.invoke('abrir_carpeta',{ruta:u})},true);
{const st=document.createElement('style');st.textContent=`
.fgal img{width:144px;height:81px;object-fit:cover;border:2px solid var(--ink);flex:none;background:rgba(0,0,0,.08)}
.pgs{display:flex;align-items:center;gap:6px;flex:none}.pgs small{color:var(--on-wood-soft);font-size:12.5px;white-space:nowrap}
.tag.gb{font:inherit;cursor:pointer;opacity:.6}.tag.gb.on{opacity:1;outline:2px solid currentColor}
.bkd{line-height:1.45;max-height:9em;overflow:auto}
.dcode{display:flex;align-items:center;gap:12px;margin:10px 0 6px}.dcode b{font-family:var(--f-mono,monospace);font-size:28px;letter-spacing:.12em;background:var(--paper);color:var(--ink);padding:6px 14px;border:3px solid var(--wood-edge)}
.banner.ngf{display:flex;align-items:center}.banner.ngf .in{width:150px}
.qres .qwait{display:block;padding:8px 10px;opacity:.75}
.half .hnot{margin:0 0 10px;padding:7px 10px;border:2px dashed var(--wood-edge);font-size:13px;line-height:1.35}
`;document.head.appendChild(st)}

usarFoto(FOTO_ADENTRO);
cargarTaller();
// para revisar el taller por dentro: solo si quien depura lo pide antes de que cargue la página
if(window.__thdbg)window.__ev=s=>eval(s);
