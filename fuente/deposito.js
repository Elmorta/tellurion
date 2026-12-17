/* ---------- el depósito y el árbol: lo que reemplaza a la pared y a la mesa ----------
   Depósito: lo que guardaste, en cofres que se arman solos, con el sello de si sirve para tus casas,
   avisos (salió para tu versión, abandonado, choca con el server), racimos de agregados y un estado
   por mod. Árbol: un pack que crece de una semilla con lo que traen los modpacks reales.
   Nada de IA: categorías, versiones y dependencias de Modrinth, y reglas fijas. */
(()=>{const s=document.createElement('style');s.textContent=`
.dp *{box-sizing:border-box}.dp{display:flex;flex-direction:column;gap:10px;max-height:min(78vh,760px);overflow:auto;padding-right:2px}
.dp .fila{display:flex;gap:6px;flex-wrap:wrap;align-items:center}.dp .sub{font-size:12.5px;opacity:.75;margin:0}
.dp .chp{border:2px solid var(--ink-soft);background:transparent;padding:2px 9px;font-size:12.5px;color:var(--ink)}
.dp .chp[aria-pressed=true]{background:var(--ink);color:var(--paper);border-color:var(--ink)}
.dp .av{display:grid;grid-template-columns:22px minmax(0,1fr) auto;gap:8px;align-items:center;border:2px solid var(--ink-soft);padding:6px 8px;font-size:13px}
.dp .av small{display:block;opacity:.75}
.dp .cofres{display:grid;grid-template-columns:repeat(auto-fill,minmax(128px,1fr));gap:8px}
.dp .cof{border:2px solid var(--ink-soft);background:transparent;padding:0;text-align:left;color:var(--ink);display:flex;flex-direction:column;min-width:0}
.dp .cof .tp{height:9px;background:var(--c)}.dp .cof .cu{padding:5px 8px}.dp .cof b{display:block;font-size:14.5px}.dp .cof small{opacity:.7;font-size:12px}
.dp .cof[aria-pressed=true]{outline:3px solid var(--lamp,#efbd52)}
.dp .ic{width:30px;height:30px;flex:none;display:inline-grid;place-items:center;font:700 12px/1 system-ui;color:#fff;image-rendering:pixelated;object-fit:cover}
.dp .ic.c{width:20px;height:20px;font-size:9px}
.dp .mod{display:grid;grid-template-columns:30px minmax(0,1fr);gap:8px;padding:7px 0;border-bottom:1px solid rgba(0,0,0,.12)}
.dp .mod.des{opacity:.45}.dp .mod .n{font-weight:700;cursor:pointer}.dp .mod .d{font-size:12.5px;opacity:.8}
.dp .sello{font-size:11px;font-weight:700;padding:0 5px;border:1.5px solid;margin-left:5px;white-space:nowrap}
.dp .sello.ok{color:#3f6a26;border-color:#3f6a26}.dp .sello.no{opacity:.6}
.dp .est{display:flex;gap:4px;flex-wrap:wrap;margin-top:4px}.dp .est button{font-size:11.5px;padding:1px 7px;border:1.5px solid var(--ink-soft);background:transparent;color:var(--ink)}
.dp .est button[aria-pressed=true]{background:var(--ink);color:var(--paper)}
.dp .rac{margin-left:10px;padding-left:10px;border-left:3px solid rgba(0,0,0,.15)}.dp .rac .mod{grid-template-columns:20px minmax(0,1fr);padding:4px 0;border:0}
.dp input.in{width:100%}
.dp .salud{display:grid;grid-template-columns:repeat(auto-fit,minmax(92px,1fr));gap:5px}
.dp .salud div{border:2px solid var(--ink-soft);padding:4px 7px}.dp .salud b{display:block;font-size:16px}.dp .salud small{opacity:.75;font-size:11.5px}.dp .salud .mal{border-color:#a8742a;background:rgba(239,189,82,.25)}
.dp .seca{border:2px dashed #a8742a;padding:6px 9px;font-size:13px;background:rgba(239,189,82,.15)}
.dp .arbol{position:relative;padding-left:26px}.dp .arbol::before{content:"";position:absolute;left:8px;top:4px;bottom:4px;width:8px;background:#7a5132;border-radius:4px}
.dp .rama{position:relative;margin-bottom:10px}.dp .rama::before{content:"";position:absolute;left:-18px;top:13px;width:18px;height:4px;background:#7a5132}
.dp .rama .cab{display:flex;gap:6px;align-items:center;flex-wrap:wrap}.dp .rama .cab b{flex:1;min-width:0;font-size:15px}.dp .rama .por{font-size:12px;opacity:.75;margin:1px 0 4px}
.dp .hojas{display:flex;flex-wrap:wrap;gap:4px}
.dp .hoja{display:inline-flex;align-items:center;gap:4px;border:2px solid #4f7431;background:rgba(79,116,49,.12);padding:1px 7px 1px 2px;font-size:12.5px;border-radius:10px 2px 10px 2px;color:var(--ink);cursor:pointer}
.dp .hoja.nueva{animation:dpbrota .6s ease-out}.dp .hoja.mala{border-color:#a8742a;border-style:dashed;background:rgba(239,189,82,.2)}
.dp .tronco .hoja{border-color:#7a5132;font-weight:700}
.dp .raices{border-top:3px dotted #7a5132;padding-top:5px;font-size:12.5px;opacity:.8}
@keyframes dpbrota{from{transform:scale(.3);opacity:0}to{transform:none;opacity:1}}
@media (prefers-reduced-motion:reduce){.dp .hoja.nueva{animation:none}}`;document.head.appendChild(s)})();

const DP={cofre:null,para:null,solo:false,q:'',avisos:[],nuevas:new Set()};
const DP_COL={Tecnología:'#5b7a8c',Magia:'#7d5a9c',Mundo:'#5d8a4a',Bichos:'#9c5a3c',Aventura:'#3c6f9c',Comida:'#a0603c',Construir:'#a07a3c',Rendimiento:'#6f6f6f',Utilidad:'#7a6a4a',Social:'#4a7a6f',Librería:'#8a8a8a'};
// choques que no dice Modrinth pero se saben (lo de zambra del 28/11)
const CHOQUES=[['distanthorizons','chunky','con Chunky en el server, echa a los amigos al entrar']];
const icDe=(m,c)=>m.icono?`<img class="ic${c?' c':''}" src="${esc(m.icono)}" alt="" loading="lazy">`:`<span class="ic${c?' c':''}" style="background:${hexDe(m.colorRaw)||DP_COL[m.cat]||'#7a5132'}">${esc((m.n||'?').replace(/[^A-Za-z0-9 ]/g,'').split(' ').filter(Boolean).slice(0,2).map(w=>w[0]).join('').toUpperCase())}</span>`;
// las versiones de tus casas: "NeoForge 1.21.1" con el nombre de la casa
function versCasas(){const out=[],vis=new Set();for(const h of (typeof houses!=='undefined'?houses:[])){const c=h.casa;if(!c||!c.minecraft||!c.cargador)continue;
  const v=`${CARG[String(c.cargador).toLowerCase()]||c.cargador} ${c.minecraft}`;if(ldr(v)==='Vanilla'||vis.has(v+c.nombre))continue;vis.add(v+c.nombre);out.push({v,n:nombreDe(c),casa:c})}return out}
// librerías y puentes: van solas como raíces, nunca como hoja
const NOHOJA=['sinytra-connector','connector','forgified-fabric-api','connector-extras','kotlin-for-forge','cloth-config','architectury-api'];
const esLib=m=>!m||m.cat==='Librería'||(m.cats||[]).includes('library')||(m.mcats||[]).includes('library')||NOHOJA.includes(m.id)||/(^|[\s\[(])(api|lib|library|core)([\s\])]|$)/i.test(m.n);
const estDe=m=>(m.raw&&m.raw.estado)||'';
function ponerEstado(m,e){if(!m.raw)m.raw={};m.raw.estado=m.raw.estado===e?'':e;guardarPared()}
// un agregado cuelga de su mod madre si la pide o si se llama "Madre: algo"
function madreDe(m,ids){const d=(DEPS[m.id]||[]).find(x=>x!==m.id&&ids.has(x)&&ALL[x]&&ALL[x].cat!=='Librería');if(d)return d;
  for(const id of ids){const o=ALL[id];if(!o||o===m||o.n.length<4)continue;if(m.n.toLowerCase().startsWith(o.n.toLowerCase()+':'))return id}return null}

/* ---- avisos: una vez por día, una sola consulta a Modrinth (de a 60 mods) ---- */
async function chequeoDiario(forzar){let ult=0,viejos=[];try{ult=+localStorage.getItem('th-dep-chequeo')||0;viejos=JSON.parse(localStorage.getItem('th-dep-avisos')||'[]')}catch(e){}
  DP.avisos=viejos;if(!forzar&&Date.now()-ult<864e5)return;
  const vs=versCasas().map(x=>x.v),ids=wall.mods.map(m=>m.id),antes={};for(const id of ids)for(const v of vs)antes[id+'|'+v]=okFor(id,v);
  try{await proyectos(ids)}catch(e){return}
  try{localStorage.setItem('th-dep-chequeo',String(Date.now()))}catch(e){}
  const nuevos=[];for(const id of ids)for(const v of vs)if(antes[id+'|'+v]===false&&okFor(id,v))nuevos.push({k:'sale',id,v,t:Date.now()});
  DP.avisos=[...nuevos,...DP.avisos.filter(a=>a.k==='sale'&&Date.now()-a.t<14*864e5&&!nuevos.some(n=>n.id===a.id&&n.v===a.v))];
  try{localStorage.setItem('th-dep-avisos',JSON.stringify(DP.avisos))}catch(e){}
  guardarPared();if(panel&&view.sub==='pared'&&DP.render)DP.render()}
function avisosAhora(){const out=[],vc=versCasas();
  for(const a of DP.avisos){const m=ALL[a.id];if(m&&wall.mods.includes(m))out.push({ic:'🌱',t:`Ya salió ${m.n} para ${a.v}`,s:'Antes no había versión para tu casa.',id:a.id})}
  for(const m of wall.mods){if(estDe(m)==='des'||!m.upd)continue;const dias=(Date.now()-Date.parse(m.upd))/864e5;
    if(dias>540)out.push({ic:'💤',t:`${m.n} no se actualiza hace ${Math.floor(dias/30)} meses`,s:'Puede que esté abandonado.',id:m.id})}
  for(const [a,b,por] of CHOQUES){const m=ALL[a];if(!m||!wall.mods.includes(m))continue;
    for(const x of vc)if(JSON.stringify(x.casa.mods||'').toLowerCase().includes(b))out.push({ic:'⚔️',t:`${m.n} choca con ${x.n}`,s:`${x.n} trae ${b}: ${por}.`,id:a})}
  return out.slice(0,6)}

/* ---- el depósito ---- */
const _paredVieja=openPared;
openPared=function(withChest){if(withChest)return _paredVieja(true);
  const el=openPanel('','shelf','pared');let nuevoCofre=false,aCofre=null;
  const vc=versCasas();if(!DP.para&&vc.length)DP.para=vc[0].v;
  const render=DP.render=()=>{if(!panel||view.sub!=='pared')return;
    const sirve=id=>!DP.para||okFor(id,DP.para),ver=wall.mods.filter(m=>(!DP.solo||sirve(m.id))&&(!DP.q||m.n.toLowerCase().includes(DP.q.toLowerCase())));
    const propios=[...new Set([...wall.mods.flatMap(m=>m.groups||[]),...(DP.vacios||[])])],autos=[...new Set(wall.mods.map(m=>m.cat))].filter(c=>c!=='Librería').sort();
    const cofres=[...autos.map(c=>({k:'c:'+c,n:c,col:DP_COL[c],ms:ver.filter(m=>m.cat===c)})),...propios.map(g=>({k:'g:'+g,n:g,col:'#2f5f6f',ms:ver.filter(m=>(m.groups||[]).includes(g)),tuyo:true}))];
    if(!DP.cofre||!cofres.some(c=>c.k===DP.cofre))DP.cofre=(cofres.find(c=>c.ms.length)||cofres[0]||{}).k;
    const C=cofres.find(c=>c.k===DP.cofre),av=avisosAhora(),rv=TALLER.revisar.length;
    let h=`<div class="row1"><div class="ttl">El depósito<small>${wall.mods.length?`${wall.mods.length} mods guardados`:'vacío todavía'}</small></div><button class="x" id="cl">Cerrar</button></div><div class="dp">`;
    if(!wall.mods.length)h+=`<p>Acá queda lo que guardás: desde el árbol, desde una ficha o mandándole un link o un video al loro.</p>`;
    h+=`<div class="fila">${vc.map(x=>`<button class="chp" data-para="${esc(x.v)}" aria-pressed="${DP.para===x.v}">Para: ${esc(x.n)} · ${esc(x.v)}</button>`).join('')}
      <button class="chp" id="solo" aria-pressed="${DP.solo}">Solo lo que sirve</button>${rv?`<button class="chp" id="rev">Por revisar del loro (${rv})</button>`:''}</div>
      <input class="in" id="q" placeholder="Buscar en el depósito" value="${esc(DP.q)}" autocomplete="off">`;
    if(av.length)h+=av.map(a=>`<div class="av"><span>${a.ic}</span><div><b>${esc(a.t)}</b><small>${esc(a.s)}</small></div><button class="x" data-ver="${esc(a.id)}">Ver</button></div>`).join('');
    h+=`<div class="cofres">${cofres.map(c=>`<button class="cof" style="--c:${c.col}" data-cof="${esc(c.k)}" aria-pressed="${c.k===DP.cofre}"><span class="tp"></span><span class="cu"><b>${esc(c.n)}</b><small>${c.ms.length} mod${c.ms.length===1?'':'s'}${c.tuyo?' · tuyo':''}</small></span></button>`).join('')}
      <button class="cof" id="nc" style="--c:transparent"><span class="tp"></span><span class="cu"><b>+ Cofre nuevo</b><small>con nombre tuyo</small></span></button></div>`;
    if(nuevoCofre)h+=`<div class="fila"><input class="in" id="ncn" placeholder="Nombre del cofre (ej. Piratas con Fran)" style="flex:1;min-width:160px"><button class="btn" id="ncok">Crear</button></div><p class="sub">Después, en cada mod tocá "Al cofre…" para meterlo.</p>`;
    if(C){const ids=new Set(C.ms.map(m=>m.id)),madre={};for(const m of C.ms){const p=madreDe(m,ids);if(p)madre[m.id]=p}
      const orden={enc:0,pro:1,'':2,des:3},top=C.ms.filter(m=>!madre[m.id]).sort((a,b)=>orden[estDe(a)]-orden[estDe(b)]||a.n.localeCompare(b.n));
      const fila=(m,chico)=>{const e=estDe(m),ok=sirve(m.id);return `<div class="mod ${e==='des'?'des':''}">${icDe(m,chico)}<div><span class="n" data-fi="${esc(m.id)}">${esc(m.n)}</span>${DP.para?`<span class="sello ${ok?'ok':'no'}">${ok?'sirve':'no hay para '+esc(mcv(DP.para))}</span>`:''}
        ${chico?'':`<div class="d">${esc((m.d||'').slice(0,140))}</div><div class="est">${[['pro','Quiero probar'],['enc','Me encantó'],['des','Descartado']].map(([k,t])=>`<button data-est="${esc(m.id)}:${k}" aria-pressed="${e===k}">${t}</button>`).join('')}<button data-plant="${esc(m.id)}">Plantar en un árbol</button><button data-ac="${esc(m.id)}">Al cofre…</button><button data-sac="${esc(m.id)}">Sacar</button></div>
        ${aCofre===m.id?`<div class="fila" style="margin-top:4px">${propios.map(g=>`<button class="chp" data-mete="${esc(m.id)}|${esc(g)}" aria-pressed="${(m.groups||[]).includes(g)}">${esc(g)}</button>`).join('')||'<span class="sub">Primero creá un cofre con "+ Cofre nuevo".</span>'}</div>`:''}`}</div></div>`};
      h+=`<b style="font-size:16px">${esc(C.n)}</b>`;
      for(const m of top){h+=fila(m);const hijos=C.ms.filter(x=>madre[x.id]===m.id);if(hijos.length)h+=`<div class="rac"><span class="sub">${hijos.length} agregado${hijos.length>1?'s':''} de ${esc(m.n)}</span>${hijos.map(x=>fila(x,true)).join('')}</div>`}
      if(DP.solo&&DP.para){const esc2=wall.mods.filter(m=>(C.k==='c:'+m.cat||(m.groups||[]).includes(C.n))&&!sirve(m.id)).length;if(esc2)h+=`<p class="sub">Escondí ${esc2} que no hay para ${esc(DP.para)}.</p>`}
      if(C.ms.length)h+=`<div class="fila"><button class="btn" id="plantcof">Armar un árbol con este cofre</button></div>`}
    el.innerHTML=h+'</div>';
    const q=el.querySelector('#q');q.oninput=()=>{DP.q=q.value;clearTimeout(DP.qt);DP.qt=setTimeout(()=>{render();const n=el.querySelector('#q');n.focus();n.setSelectionRange(n.value.length,n.value.length)},250)}};
  el.onclick=e=>{const b=e.target.closest('button,[data-fi]');if(!b)return;const d=b.dataset;
    if(b.id==='cl')return closePanel();
    if(d.para){DP.para=DP.para===d.para?null:d.para;return render()}
    if(b.id==='solo'){DP.solo=!DP.solo;return render()}
    if(b.id==='rev')return _paredVieja(true);
    if(d.cof){DP.cofre=d.cof;aCofre=null;return render()}
    if(b.id==='nc'){nuevoCofre=!nuevoCofre;render();const i=el.querySelector('#ncn');if(i)i.focus();return}
    if(b.id==='ncok'){const n=(el.querySelector('#ncn').value||'').trim().slice(0,40);if(!n)return;nuevoCofre=false;DP.nuevoGrupo=n;
      const m=wall.mods.find(x=>x.id===aCofre)||null;if(m){m.groups=[...(m.groups||[]),n];guardarPared()}DP.vacios=[...(DP.vacios||[]),n];DP.cofre='g:'+n;toast(`Listo el cofre ${n}: metele mods con "Al cofre…".`);return render()}
    if(d.ver){const m=ALL[d.ver];if(m){DP.cofre='c:'+m.cat;DP.q='';render()}return}
    if(d.est){const[id,k]=d.est.split(':');const m=ALL[id];if(m){ponerEstado(m,k);render()}return}
    if(d.ac){aCofre=aCofre===d.ac?null:d.ac;return render()}
    if(d.mete){const[id,g]=d.mete.split('|');const m=ALL[id];if(!m)return;m.groups=(m.groups||[]).includes(g)?m.groups.filter(x=>x!==g):[...(m.groups||[]),g];guardarPared();return render()}
    if(d.sac){const m=ALL[d.sac];if(m){sacarDePared(m);toast(`Saqué ${m.n} del depósito.`);render()}return}
    if(d.fi){const m=ALL[d.fi];if(m)openBook(m);return}
    if(d.plant)return abrirArbolNuevo([d.plant]);
    if(b.id==='plantcof'){const C=DP.cofre||'';const ms=wall.mods.filter(m=>C==='c:'+m.cat||(m.groups||[]).includes(C.slice(2)));
      const sem=ms.filter(m=>estDe(m)!=='des'&&(!DP.para||okFor(m.id,DP.para))).sort((a,b)=>(estDe(a)==='enc'?-1:0)-(estDe(b)==='enc'?-1:0)||(b.dlRaw||0)-(a.dlRaw||0)).slice(0,3).map(m=>m.id);
      return abrirArbolNuevo(sem,C.slice(2))}};
  cargarTaller().then(()=>{render();chequeoDiario()});render()};

/* ---- el árbol ---- */
const RAMAS=[['Mundo',['Mundo'],'Mundo para explorar'],['Aventura',['Aventura','Bichos'],'Aventura y bichos'],['Tecnología',['Tecnología'],'Máquinas'],['Magia',['Magia'],'Magia'],
  ['Casa',['Construir','Comida'],'Construir y comer'],['Comodidad',['Utilidad','Social'],'Comodidad'],['Rendimiento',['Rendimiento'],'Rendimiento']];
const ARRANQUE={Mundo:3,Aventura:3,Tecnología:3,Magia:2,Casa:3,Comodidad:6,Rendimiento:4};
function nuevoBorrador(nombre,ver,sem){const D={name:nombre,ver,mods:[],mode:'arbol',likes:[],lim:{},nope:[],arbol:{semilla:sem.slice(),ramas:[],podadas:[]},envios:[]};
  mesa.drafts.push(D);mesa.draft=mesa.drafts.length-1;return D}
function abrirArbolNuevo(sem,nombre){const v=DP.para||(versCasas()[0]||{}).v||'NeoForge 1.21.1';
  const D=nuevoBorrador(nombre||`Árbol de ${ALL[sem[0]]?ALL[sem[0]].n:'algo'}`,v,sem.filter(Boolean));ARB.crecerAlAbrir=true;openMesa()}
// cuántos packs de la foto traen cada mod: con la semilla pesa 1, el resto 0,2
function puntajes(D){const S=D.arbol.semilla,con=PACKS.filter(p=>S.some(s=>p.mods.includes(s))),base=con.length>=3?con:PACKS;const P={},N={};
  for(const p of PACKS){const w=base===PACKS?1:con.includes(p)?1:.2;for(const id of p.mods){P[id]=(P[id]||0)+w;if(con.includes(p))N[id]=(N[id]||0)+1}}
  return{P,N,con:con.length,todos:base===PACKS}}
function candidatos(D,ramaK){const {P,N,con,todos}=puntajes(D),no=new Set([...D.mods,...(D.nope||[])]),r=RAMAS.find(x=>x[0]===ramaK),min=todos?0:Math.max(2,con*.15);
  return Object.keys(P).filter(id=>{const m=ALL[id];return m&&!no.has(id)&&!esLib(m)&&okFor(id,D.ver)&&(!r||r[1].includes(m.cat))&&(todos||(N[id]||0)>=min)}).sort((a,b)=>P[b]-P[a])}
function addonsDe(D,s){const no=new Set([...D.mods,...(D.nope||[])]),m=ALL[s];if(!m)return[];const {P}=puntajes(D);
  return Object.values(ALL).filter(x=>x.id!==s&&!no.has(x.id)&&!esLib(x)&&okFor(x.id,D.ver)&&((DEPS[x.id]||[]).includes(s)||m.n.length>=4&&x.n.toLowerCase().startsWith(m.n.toLowerCase()+':'))).map(x=>x.id).sort((a,b)=>(P[b]||0)-(P[a]||0))}
function porQue(D,id){const {N,con,todos}=puntajes(D),n=N[id]||0;if(todos)return 'de los más usados en modpacks';return n?`la traen ${n} de ${con} packs con tu semilla`:'de los más usados'}
function crecer(D){const A=D.arbol;A.ramas=[];const pon=(k,n,ids)=>{ids=ids.filter(id=>!D.mods.includes(id));if(!ids.length)return;D.mods.push(...ids);A.ramas.push({k,n,mods:ids})};
  D.mods=[...new Set([...A.semilla,...D.mods.filter(id=>A.ramas.some(r=>r.mods.includes(id)))])];
  for(const s of A.semilla)pon('s:'+s,`Lo que va con ${ALL[s]?ALL[s].n:s}`,addonsDe(D,s).slice(0,5));
  for(const [k,,n] of RAMAS){if(A.podadas.includes(k))continue;pon(k,n,candidatos(D,k).slice(0,ARRANQUE[k]))}}
function regar(D,k){const r=D.arbol.ramas.find(x=>x.k===k);if(!r)return[];const nu=(k.startsWith('s:')?addonsDe(D,k.slice(2)):candidatos(D,k)).slice(0,3);r.mods.push(...nu);D.mods.push(...nu);return nu}
function podar(D,k){const A=D.arbol,r=A.ramas.find(x=>x.k===k);if(!r)return;A.ramas=A.ramas.filter(x=>x!==r);A.podadas.push(k);
  D.nope=[...new Set([...(D.nope||[]),...r.mods])];D.mods=D.mods.filter(id=>!r.mods.includes(id))}
function problemas(D){const out=[],vc=versCasas();
  const sin=D.mods.filter(id=>ALL[id]&&!esLib(ALL[id])&&!okFor(id,D.ver));if(sin.length)out.push({t:`${sin.length} no ${sin.length>1?'tienen':'tiene'} versión para ${D.ver}: ${sin.slice(0,3).map(id=>ALL[id].n).join(', ')}${sin.length>3?'…':''}`,fix:'Sacarlos',hacer:()=>{D.mods=D.mods.filter(id=>!sin.includes(id))}});
  for(const [a,b] of FIGHTS)if(D.mods.includes(a)&&D.mods.includes(b))out.push({t:`${ALL[a].n} y ${ALL[b].n} se pelean`,fix:`Quedarme con ${ALL[a].n}`,hacer:()=>{D.mods=D.mods.filter(x=>x!==b)}});
  for(const [a,b,por] of CHOQUES){if(!D.mods.includes(a))continue;const x=vc.find(c=>c.v===D.ver&&JSON.stringify(c.casa.mods||'').toLowerCase().includes(b));
    if(D.mods.includes(b)||x)out.push({t:`${ALL[a]?ALL[a].n:a} ${por}${x?` (${x.n} lo trae)`:''}`,fix:`Sacar ${ALL[a]?ALL[a].n:a}`,hacer:()=>{D.mods=D.mods.filter(y=>y!==a)}})}
  return out}
const ARB={buscando:null};
const _mesaVieja=openMesa;
openMesa=async function(){await cargarTaller();
  const el=openPanel('','shelf','mesa');let busca=[],q='',buscT=0,nuevo=!mesa.drafts.length;
  const D=()=>mesa.drafts[mesa.draft];
  const render=async()=>{if(!panel||view.sub!=='mesa')return;const P=D();let h=`<div class="row1"><div class="ttl">El árbol<small>${P?esc(P.name):'armá un pack'}</small></div><button class="x" id="cl">Cerrar</button></div><div class="dp">`;
    h+=`<div class="fila">${mesa.drafts.map((x,i)=>`<button class="chp" data-pk="${i}" aria-pressed="${i===mesa.draft&&!nuevo}">${esc(x.name)}</button>`).join('')}<button class="chp" id="nv" aria-pressed="${nuevo}">+ Árbol nuevo</button><button class="chp" id="loro">Lo que trajo el loro</button></div>`;
    if(nuevo||!P){const fav=wall.mods.filter(m=>estDe(m)==='enc'||estDe(m)==='pro').slice(0,12),vs=[...new Set([...versCasas().map(x=>x.v),'NeoForge 1.21.1','Fabric 1.21.1','Forge 1.20.1','Fabric 1.20.1'])];
      ARB.sel=ARB.sel||[];ARB.ver=ARB.ver||vs[0];
      h+=`<b style="font-size:16px">Plantá una semilla</b><p class="sub">Elegí de 1 a 3 mods que te encanten. El árbol crece solo con lo que traen los modpacks que los usan.</p>
        <div class="fila">${vs.map(v=>`<button class="chp" data-v="${esc(v)}" aria-pressed="${ARB.ver===v}">${esc(v)}${versCasas().filter(x=>x.v===v).map(x=>' · '+esc(x.n)).join('')}</button>`).join('')}</div>
        ${ARB.sel.length?`<div class="fila"><b>Semilla:</b>${ARB.sel.map(id=>`<button class="hoja" data-qs="${esc(id)}">${icDe(ALL[id],1)}${esc(ALL[id].n)} ✕</button>`).join('')}</div>`:''}
        ${fav.length?`<p class="sub">De tu depósito (Me encantó y Quiero probar):</p><div class="fila">${fav.map(m=>`<button class="chp" data-ps="${esc(m.id)}" aria-pressed="${ARB.sel.includes(m.id)}">${esc(m.n)}</button>`).join('')}</div>`:''}
        <input class="in" id="bq" placeholder="Buscar un mod en Modrinth (ej. Create, Mekanism, Farmer's Delight)" value="${esc(q)}" autocomplete="off">
        ${busca.length?`<div class="fila">${busca.map(m=>`<button class="chp" data-ps="${esc(m.id)}" aria-pressed="${ARB.sel.includes(m.id)}">${esc(m.n)}</button>`).join('')}</div>`:''}
        <div class="fila"><button class="btn" id="plantar" ${ARB.sel.length?'':'disabled'}>Plantar y hacerlo crecer</button></div>`;
      el.innerHTML=h+'</div>';const bq=el.querySelector('#bq');bq.oninput=()=>{q=bq.value;clearTimeout(buscT);buscT=setTimeout(async()=>{busca=q.trim().length>=2?(await buscarModrinth(q)).slice(0,6):[];await render();const n=el.querySelector('#bq');if(n){n.focus();n.setSelectionRange(n.value.length,n.value.length)}},300)};return}
    if(!P.arbol)P.arbol={semilla:P.mods.slice(0,3),ramas:[{k:'viejo',n:'Lo que ya tenía',mods:P.mods.slice(3)}],podadas:[]};
    const A=P.arbol,st=packStats(P),pr=problemas(P),libs=P.mods.filter(id=>ALL[id]&&esLib(ALL[id])),enRamas=new Set([...A.semilla,...A.ramas.flatMap(r=>r.mods)]),sueltos=P.mods.filter(id=>!enRamas.has(id)&&!libs.includes(id));
    const hoja=id=>{const m=ALL[id]||asegurar(id),mala=!okFor(id,P.ver);return `<span class="hoja ${DP.nuevas.has(id)?'nueva':''} ${mala?'mala':''}" data-fi="${esc(id)}" title="${esc(porQue(P,id))}">${icDe(m,1)}${esc(m.n)}</span>`};
    h+=`<p class="sub">${esc(P.ver)} · ${fotoLista.trayendo?'trayendo lo de Modrinth…':TALLER.foto===P.ver?`${PACKS.length} modpacks de referencia`:'esperando la foto de Modrinth'}</p>
      <div class="salud"><div><b>${P.mods.length-libs.length}</b><small>mods + ${libs.length} librerías</small></div><div class="${st.short?'mal':''}"><b>${st.ram} GB</b><small>de RAM</small></div><div><b>${Math.round(st.mb)} MB</b><small>a bajar</small></div><div><b>~${st.boot} s</b><small>en abrir</small></div><div class="${pr.length?'mal':''}"><b>${pr.length?pr.length+' problema'+(pr.length>1?'s':''):'Todo bien'}</b><small>${pr.length?'abajo, con arreglo':'sin choques'}</small></div></div>
      ${pr.map((p,i)=>`<div class="seca">🍂 <b>${esc(p.t)}</b> <button class="x" data-fix="${i}">${esc(p.fix)}</button></div>`).join('')}
      <div class="arbol"><div class="rama tronco"><div class="cab"><b>Tronco</b><button class="x" id="resem">Cambiar semilla</button></div><div class="por">lo que plantaste</div><div class="hojas">${A.semilla.map(hoja).join('')}</div></div>
      ${A.ramas.map(r=>`<div class="rama"><div class="cab"><b>${esc(r.n)}</b><button class="x" data-regar="${esc(r.k)}">Regar</button><button class="x" data-podar="${esc(r.k)}">Podar</button></div><div class="por">${r.mods.length} mods · tocá uno para ver su ficha</div><div class="hojas">${r.mods.filter(id=>P.mods.includes(id)).map(hoja).join('')}</div></div>`).join('')}
      ${sueltos.length?`<div class="rama"><div class="cab"><b>Injertos</b></div><div class="por">los que sumaste a mano</div><div class="hojas">${sueltos.map(hoja).join('')}</div></div>`:''}
      <div class="raices">Raíces: ${libs.length} librerías que entran solas${libs.length?` (${libs.slice(0,4).map(id=>esc(ALL[id].n)).join(', ')}${libs.length>4?'…':''})`:''}. No hace falta tocarlas.</div></div>
      ${A.podadas.length?`<p class="sub">Podaste: ${A.podadas.map(k=>esc((RAMAS.find(r=>r[0]===k)||[k,0,k.startsWith('s:')?'agregados de '+(ALL[k.slice(2)]||{n:''}).n:k])[2])).join(', ')}. No vuelven a crecer. <button class="x" id="desp">Deshacer la última</button></p>`:''}
      <input class="in" id="bq" placeholder="Injertar: buscar un mod para sumarlo" value="${esc(q)}" autocomplete="off">
      ${busca.length?`<div class="fila">${busca.map(m=>`<button class="chp" data-inj="${esc(m.id)}">${esc(m.n)}</button>`).join('')}</div>`:''}
      <div id="test">${P.testHtml||''}</div>
      <div class="fila"><button class="btn" id="probar">Probar</button><button class="x" id="casa">Armar una casa con esto</button><button class="x" id="mrp">Exportar .mrpack</button><button class="x" id="guardar">Guardar todo en el depósito</button><button class="x" id="borrar">Tirar el árbol</button></div>
      ${(P.envios||[]).length?`<p class="sub"><b>Versiones:</b> ${P.envios.slice(-4).reverse().map((v,i,a)=>`v${P.envios.length-i} (${esc(cuando(v.t))}${v.mas!=null?`: +${v.mas}, −${v.menos}`:''})`).join(' · ')}</p>`:''}`;
    el.innerHTML=h+'</div>';
    const bq=el.querySelector('#bq');bq.oninput=()=>{q=bq.value;clearTimeout(buscT);buscT=setTimeout(async()=>{busca=q.trim().length>=2?(await buscarModrinth(q)).slice(0,6):[];await render();const n=el.querySelector('#bq');if(n){n.focus();n.setSelectionRange(n.value.length,n.value.length)}},300)}};
  const version=P=>{const prev=(P.envios||[]).slice(-1)[0],ms=P.mods.slice();P.envios=[...(P.envios||[]),{t:Date.now(),mods:ms,mas:prev?ms.filter(x=>!prev.mods.includes(x)).length:null,menos:prev?prev.mods.filter(x=>!ms.includes(x)).length:null}].slice(-20)};
  el.onclick=async e=>{const b=e.target.closest('button,[data-fi]');if(!b)return;const d=b.dataset,P=D();DP.nuevas.clear();
    if(b.id==='cl')return closePanel();
    if(d.pk!=null){mesa.draft=+d.pk;nuevo=false;q='';busca=[];return render()}
    if(b.id==='nv'){nuevo=true;ARB.sel=[];q='';busca=[];return render()}
    if(b.id==='loro'){mesa.tab='loro';return _mesaVieja()}
    if(d.v){ARB.ver=d.v;return render()}
    if(d.ps||d.qs){const id=d.ps||d.qs;ARB.sel=ARB.sel.includes(id)?ARB.sel.filter(x=>x!==id):[...ARB.sel,id].slice(-3);return render()}
    if(b.id==='plantar'){const sem=ARB.sel.slice(),N=nuevoBorrador(`Árbol de ${ALL[sem[0]].n}`,ARB.ver,sem);nuevo=false;q='';busca=[];ARB.sel=[];await plantar(N);return}
    if(d.fi){const m=ALL[d.fi];if(m)openBook(m);return}
    if(!P)return;
    if(d.fix!=null){const p=problemas(P)[+d.fix];if(p){p.hacer();toast('Listo.')}return render()}
    if(d.regar){if(TALLER.foto!==P.ver){toast('Todavía no llegó lo de Modrinth para esta versión. Probá en un ratito.');return}const nu=regar(P,d.regar);
      if(!nu.length)toast('Esa rama ya no tiene más para crecer.');else{nu.forEach(x=>DP.nuevas.add(x));toast(`Creció: ${nu.map(x=>ALL[x].n).join(', ')}.`)}revisarDeps();return render()}
    if(d.podar){podar(P,d.podar);toast('Podada. No vuelve a crecer en este árbol.');return render()}
    if(b.id==='desp'){const k=P.arbol.podadas.pop();const r=RAMAS.find(x=>x[0]===k);if(r){P.nope=(P.nope||[]).filter(id=>!(ALL[id]&&r[1].includes(ALL[id].cat)));
      const ids=candidatos(P,k).slice(0,ARRANQUE[k]);P.mods.push(...ids);P.arbol.ramas.push({k,n:r[2],mods:ids})}else if(k&&k.startsWith('s:')){P.nope=[];const ids=addonsDe(P,k.slice(2)).slice(0,5);P.mods.push(...ids);P.arbol.ramas.push({k,n:`Lo que va con ${ALL[k.slice(2)].n}`,mods:ids})}return render()}
    if(b.id==='resem'){nuevo=true;ARB.sel=P.arbol.semilla.slice();ARB.ver=P.ver;return render()}
    if(d.inj){if(!P.mods.includes(d.inj)){P.mods.push(d.inj);DP.nuevas.add(d.inj);toast(`Injerté ${ALL[d.inj].n}.`);revisarDeps()}q='';busca=[];return render()}
    if(b.id==='probar'){version(P);return runTest(el,P,render)}
    if(b.id==='casa'){version(P);return casaDePack(P)}
    if(b.id==='mrp'){version(P);return exportarPack(P)}
    if(b.id==='guardar'){let n=0;for(const id of P.mods)if(ALL[id]&&!esLib(ALL[id])&&colgarDesdeMesa(id,'la mesa'))n++;toast(n?`Guardé ${n} en el depósito.`:'Ya estaban todos en el depósito.');return}
    if(b.id==='borrar'){if(!b.dataset.seguro){b.dataset.seguro=1;b.textContent='Tocá de nuevo para tirarlo';return}mesa.drafts.splice(mesa.draft,1);mesa.draft=mesa.drafts.length-1;nuevo=mesa.draft<0;toast('Tiré el árbol.');return render()}};
  const plantar=async P=>{mesa.draft=mesa.drafts.indexOf(P);await render();try{await fotoLista(P.ver,render)}catch(e){}
    if(TALLER.foto!==P.ver){toast('Modrinth no contesta: el árbol crece cuando vuelva.');return render()}crecer(P);P.mods.forEach(x=>DP.nuevas.add(x));revisarDeps();await render()};
  el.addEventListener('th-datos',()=>{if(!el.querySelector('#bq:focus'))render()});
  if(ARB.crecerAlAbrir&&D()){ARB.crecerAlAbrir=false;nuevo=false;return plantar(D())}
  const P=D();if(P)catalogo(P.ver).catch(()=>{});render()};
// para probar desde afuera sin tocar el mouse: solo si en esta compu está la marca th-debug
try{if(localStorage.getItem('th-debug')==='1')window.__th={openPared:x=>openPared(x),openMesa:()=>openMesa(),cargarTaller,versCasas,crecer,regar,podar,problemas,
  get panel(){return panel},get wall(){return wall},get mesa(){return mesa},get PACKS(){return PACKS},get ALL(){return ALL},get foto(){return TALLER.foto}}}catch(e){}
