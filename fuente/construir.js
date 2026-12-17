/* ---------- construir: link del dueño, IP, mundo propio, otro launcher, .mrpack ---------- */
// el orden en que se llenan los árboles (el del medio primero)
const ORDEN=[1,2,0,3,4,5,...TREES.map((_,k)=>k).slice(6)];
REAL.sobran=[];REAL.creando=null;
const libre=()=>{const f=ORDEN.find(k=>houses[k]&&!houses[k].casa&&!houses[k].creando&&houses[k].state!=='building');return f==null?-1:f};
// cuántos árboles van a hacer falta la próxima vez (el bosque se arma al abrir Treehouse)
function pedirArboles(n){n=Math.min(14,Math.max(6,n+(n%2)));let ok=false;try{if(+localStorage.getItem('th-arboles')<n){localStorage.setItem('th-arboles',String(n))}ok=+localStorage.getItem('th-arboles')>=n}catch(e){}return ok}

function ponerCasa(c,i,instant=true){const h=houses[i];c.arbol=i;TH.invoke('casa_arbol',{id:c.id,arbol:i}).catch(()=>{});
  h.casa=c;h.th=null;h.callado=false;h.pingado=false;h.build(infoDe(c),instant);if(instant){mundoCartel(h);setTimeout(()=>pingCasa(h),400)}return h}
// la casa que no entra en el bosque queda esperando lugar
function sobra(c){REAL.sobran.push(c);TH.invoke('casa_arbol',{id:c.id,arbol:-1}).catch(()=>{});pintarSobran();
  const mas=pedirArboles(houses.filter(h=>h.casa).length+REAL.sobran.length+1);
  toast(`${nombreDe(c)} no entra en el bosque: está abajo, en «más casas».${mas?' La próxima vez que abras Treehouse hay más árboles.':''}`,6500)}
// cuando se libera un árbol, entra la primera que estaba esperando
function sobrantes(){while(REAL.sobran.length){const i=libre();if(i<0)break;ponerCasa(REAL.sobran.shift(),i)}pintarSobran()}
function pintarSobran(){let b=$('#thMas');const n=REAL.sobran.length;
  if(!n){if(b)b.remove();return}
  if(!b){b=document.createElement('button');b.id='thMas';b.className='board th-muestra';b.style.cssText='cursor:pointer;font-family:inherit;border:0';b.onclick=openSobran;document.body.appendChild(b)}
  b.textContent=n>1?`${n} casas más`:`1 casa más: ${nombreDe(REAL.sobran[0])}`}
function openSobran(){const el=openPanel('','','house');let pick=null;
  const render=()=>{let s=head('Más casas','no entran en el bosque');
    s+=`<p class="lead">Elegí una y con qué casa del bosque cambiarla de lugar. La que sale no se borra: queda acá.</p><div class="list">${REAL.sobran.map((c,k)=>`<button class="world ${pick===k?'sel':''}" data-k="${k}"><canvas data-g="${c.tipo==='mundo'?'world':c.tipo==='pack'?'chest':c.tipo==='ip'?'ip':'link'}"></canvas><div><b>${esc(nombreDe(c))}</b><span>${esc(verTxt(c))}</span></div></button>`).join('')}</div>`;
    if(pick!=null)s+=`<span class="lbl">En lugar de</span><div class="list">${houses.filter(h=>h.casa).map(h=>`<button class="world" data-i="${h.i}" ${RUN[h.casa.id]&&RUN[h.casa.id].activo?'disabled':''}><canvas data-g="link"></canvas><div><b>${esc(h.name)}</b><span>${esc(WOODS[h.t.sp].name)}</span></div></button>`).join('')}</div>`;
    el.innerHTML=s;el.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>closePanel());
    el.querySelectorAll('canvas[data-g]').forEach(c=>{c.width=10;c.height=10;c.getContext('2d').drawImage(glyph(c.dataset.g),0,0)});
    el.querySelectorAll('[data-k]').forEach(b=>b.onclick=()=>{pick=+b.dataset.k;render()});
    el.querySelectorAll('[data-i]').forEach(b=>b.onclick=()=>{const h=houses[+b.dataset.i],sale=h.casa,entra=REAL.sobran.splice(pick,1)[0];
      REAL.sobran.push(sale);TH.invoke('casa_arbol',{id:sale.id,arbol:-1}).catch(()=>{});h.casa=null;h.clear();h.state='empty';
      ponerCasa(entra,h.i);pintarSobran();closePanel();focusTree(h.i);toast(`${nombreDe(entra)} entró en lugar de ${nombreDe(sale)}.`)})};
  render()}

// la casa se ve construyéndose mientras Treehouse la arma (bajar mods, copiar de otro launcher...)
const PASO_IMP={mods:'Copiando los mods',config:'Copiando la configuración',saves:'Copiando los mundos',resourcepacks:'Copiando las texturas',shaderpacks:'Copiando los shaders'};
THEV.listen('bajando',e=>{const k=REAL.creando,p=e.payload||{};if(!k)return;k.h.paso=`Bajando ${p.n} de ${p.total}`;refreshSign(k.h)});
THEV.listen('importando',e=>{const k=REAL.creando,p=e.payload||{};if(!k)return;k.h.paso=`${PASO_IMP[p.que]||'Copiando '+p.que} · ${p.paso} de ${p.total}`;refreshSign(k.h)});
async function armar(i,nombre,kind,crear,instalar=true){
  if(REAL.creando){toast('Esperá a que termine la casa que estoy armando.');return null}
  if(i<0||!houses[i]||houses[i].casa)i=libre();
  const h=i>=0?houses[i]:null;
  if(h){h.creando=true;h.callado=false;h.esperando=true;h.paso='Arrancando';h.build({kind,name:nombre,online:false,ver:'',faces:[],day:1,last:'todavía sin jugar'},false);focusTree(i)}
  REAL.creando={h:h||{paso:''}};
  let c;try{c=await crear()}catch(e){REAL.creando=null;if(h){h.creando=false;h.esperando=false;h.paso=null;h.clear();h.state='empty';refreshSign(h)}toast(String(e),7000);return null}
  REAL.creando=null;
  if(!h){sobra(c);return c}
  h.creando=false;c.arbol=i;TH.invoke('casa_arbol',{id:c.id,arbol:i}).catch(()=>{});h.casa=c;Object.assign(h,infoDe(c));h.paso='Arrancando';refreshSign(h);
  if(!instalar){h.esperando=false;return c}
  RUN[c.id]=nuevoRun('instalar');
  try{await TH.invoke('motor_correr',{casa:c.id,accion:'instalar'})}catch(e){RUN[c.id].activo=false;RUN[c.id].log.push({t:'falla',m:String(e)});h.esperando=false;h.callado=true}
  return c}
// un árbol a medio construir sin casa todavía: tocarlo dice cómo va
{const orig=clickAt;clickAt=function(x,y){const p=pickAt(x,y);
  if(p&&(p.type==='tree'||p.type==='sign')&&p.i===view.focus&&houses[p.i].creando){toast(`La estoy armando: ${houses[p.i].paso||'arrancando'}.`);return}
  orig(x,y)}}

const MUNDO_DEF=()=>`Mundo de ${nombreEnUso()||'nadie'}`.slice(0,40);
const deUnirse=u=>{const m=/^treehouse:\/*unirse\/([A-Za-z0-9_\-]+)/i.exec(u);if(!m)return null;try{return decodeURIComponent(escape(atob(m[1].replace(/-/g,'+').replace(/_/g,'/'))))}catch(e){return null}};
const deIp=u=>{const m=/^treehouse:\/*ip\/([^\s/?#]+)/i.exec(u);return m?decodeURIComponent(m[1]):null};

openBuild=function(i,preset){preset=preset||{};if(i<0||!houses[i]||houses[i].casa){i=libre()}
  const t=TREES[i>=0?i:0],el=openPanel('','','house');
  const st={src:preset.link?'link':preset.ip?'ip':preset.pack?'pack':preset.src||null,world:'nuevo',vers:null,carg:null,mc:'',cg:'vanilla',imp:null,op:-1,trW:true,trO:true,ping:null,pinging:false,elegirVer:false,ruta:preset.ruta||null};
  REAL.consulta={m:null,err:null,corriendo:false};const q=REAL.consulta;
  const madera=i>=0?`Esta casa va a ser de ${WOODS[t.sp].name}.`:'El bosque está lleno: esta casa queda abajo, en «más casas», hasta que haya lugar.';
  const verSel=(id,lista,val)=>`<select class="in" id="${id}">${lista.map(v=>`<option value="${esc(v)}" ${v===val?'selected':''}>${esc(v)}</option>`).join('')}</select>`;
  const pedirVers=()=>{if(st.vers)return;st.vers='…';TH.invoke('versiones_minecraft').then(v=>{st.vers=v;if(!st.mc)st.mc=v[0];pedirCarg();render()},e=>{st.vers=null;toast(String(e))})};
  const pedirCarg=()=>{const mc=st.mc;st.carg=null;TH.invoke('cargadores_para',{mc}).then(v=>{if(st.mc!==mc)return;st.carg=v;if(!v.some(x=>x.id===st.cg))st.cg='vanilla';render()})};
  const render=()=>{let s=head('Construir casa',{link:'servidor de un amigo',ip:'servidor por IP',mundo:'mundo propio',otro:'traer de otro launcher',pack:'pack de Modrinth'}[st.src]||'¿qué va adentro?');
    if(!st.src)s+=`<p class="lead">${madera}</p><div class="choices">
      <button class="choice big" data-src="link"><canvas data-g="link"></canvas><div><b>Pegar el link del dueño</b><span>El que te pasó el dueño del server. Baja los mods solo.</span></div></button>
      <button class="choice" data-src="ip"><canvas data-g="ip"></canvas><div><b>IP de un servidor</b><span>Uno común, sin mods.</span></div></button>
      <button class="choice" data-src="mundo"><canvas data-g="world"></canvas><div><b>Mundo propio</b><span>Para jugar solo. Uno nuevo o uno que ya tengas.</span></div></button>
      <button class="choice" data-src="otro"><canvas data-g="chest"></canvas><div><b>Traer de otro launcher</b><span>CurseForge, Prism, Modrinth App, MultiMC o ATLauncher. Se copia, el original queda.</span></div></button></div>
      <p class="note">Un .mrpack o la carpeta de un mundo también se pueden soltar arriba de la ventana.</p>`;
    else if(st.src==='link')s+=`<label class="lbl" for="lk">Link del dueño</label><div class="row" style="flex-wrap:nowrap"><input class="in" id="lk" placeholder="Pegá acá el link que te pasaron" autocomplete="off" spellcheck="false"><button class="btn" id="paste">Pegar</button></div>
      <div id="found"></div><div class="foot"><button class="btn lamp" id="go" disabled>Construir</button><button class="x" id="back">Volver</button></div><p class="tiny" id="gohint">Pegá el link para seguir.</p>`;
    else if(st.src==='ip'){const p=st.ping;s+=`<label class="lbl" for="lk">IP o dirección</label><input class="in" id="lk" placeholder="mc.ejemplo.com o 181.23.45.10:25565" autocomplete="off" spellcheck="false" value="${esc(st.dir||'')}">
      <div id="found">${st.pinging?'<div class="steps"><div class="stp now"><i></i>Preguntándole al servidor</div></div>':p?(p.prendido?`<div class="found"><canvas data-g="ip"></canvas><div><b>${esc(p.version||'Prendido')}</b><span>${p.jugadores||0} de ${p.max||'?'} conectados${p.ms?` · ${p.ms} ms`:''}</span></div></div>`:'<p class="note">No contesta. Si sabés la versión, elegila y la construyo igual.</p>'):''}</div>
      ${st.elegirVer||(p&&!p.prendido)?`<label class="lbl" for="vv">Versión de Minecraft</label>${Array.isArray(st.vers)?verSel('vv',st.vers,st.mc):'<p class="tiny">Buscando las versiones…</p>'}`:p&&p.prendido?'<p class="tiny"><button class="lnkb" id="ev">Elegir la versión a mano</button></p>':''}
      <label class="lbl" for="nm">Nombre de la casa</label><input class="in" id="nm" placeholder="Como quieras" value="${esc(st.nm||'')}">
      <p class="note">Sin mods: para servers de Paper, Spigot o Minecraft común. Si pide cuenta original, entrá con Microsoft desde tu personaje.</p>
      <div class="foot"><button class="btn lamp" id="go" ${st.dir?'':'disabled'}>Construir</button><button class="x" id="back">Volver</button></div>`}
    else if(st.src==='mundo'){s+=`<div class="seg" role="tablist"><button data-w="nuevo" class="${st.world==='nuevo'?'on':''}">Nuevo</button><button data-w="traer" class="${st.world==='traer'?'on':''}">Uno que ya tengo</button></div>`;
      if(st.world==='nuevo'){const C=st.carg;s+=`<label class="lbl" for="nm">Nombre</label><input class="in" id="nm" value="${esc(st.nm||MUNDO_DEF())}" maxlength="40">
        <label class="lbl" for="vv">Versión</label>${Array.isArray(st.vers)?verSel('vv',st.vers,st.mc):'<p class="tiny">Buscando las versiones…</p>'}
        <label class="lbl">Con mods</label>${C?`<div class="seg" id="cg">${C.map(x=>`<button data-cg="${x.id}" class="${st.cg===x.id?'on':''}" title="${esc(x.version)}">${esc(x.id==='vanilla'?'Sin mods':x.nombre)}</button>`).join('')}</div>`:'<p class="tiny">Fijándome qué cargadores hay para esa versión…</p>'}
        <p class="note">El mundo lo creás adentro del juego la primera vez (semilla, modo y dificultad se eligen ahí). Los mods los sumás después desde la casa o el taller.</p>
        <div class="foot"><button class="btn lamp" id="go" ${Array.isArray(st.vers)?'':'disabled'}>Construir</button><button class="x" id="back">Volver</button></div>`}
      else s+=`<p class="lead" style="margin-top:10px">Soltá la carpeta del mundo (la que tiene el level.dat) o un .zip.</p><div id="dz"></div><div class="row" style="margin-top:6px"><button class="x" id="zip">Elegir un .zip</button></div>
        <p class="note">Se copia. El original queda como está. La versión de Minecraft sale del mundo.</p><div class="foot"><button class="x" id="back">Volver</button></div>`}
    else if(st.src==='otro'){const I=st.imp;
      if(!I)s+=`<div class="steps"><div class="stp now"><i></i>Buscando en CurseForge, Prism, Modrinth App, MultiMC y ATLauncher</div></div>`;
      else if(!I.length)s+=`<p class="lead">No encontré instancias de otros launchers en esta compu.</p><p class="note">Busqué en las carpetas de siempre de CurseForge, Prism, Modrinth App, MultiMC y ATLauncher. Si exportaste un pack (.mrpack), soltalo arriba de la ventana.</p>`;
      else{const G={};I.forEach((x,k)=>{(G[x.launcher]||(G[x.launcher]=[])).push([x,k])});
        s+=`<p class="lead">Encontré estos en tu compu:</p>${Object.entries(G).map(([ln,ps])=>`<span class="lbl">${esc(ln)}</span><div class="list">${ps.map(([x,k])=>`<button class="world ${st.op===k?'sel':''}" data-op="${k}">${x.icono?`<img src="${esc(x.icono)}" alt="" style="width:30px;height:30px;image-rendering:pixelated">`:'<canvas data-g="chest"></canvas>'}<div><b>${esc(x.nombre)}</b><span>${esc(verTxt({minecraft:x.minecraft,cargador:x.cargador,instalada:true})||'versión desconocida')} · ${x.mods} mods${x.mundos?` · ${x.mundos} ${x.mundos>1?'mundos':'mundo'}`:''}</span></div></button>`).join('')}</div>`).join('')}`;
        const faltan=['CurseForge','Prism Launcher','Modrinth App','MultiMC','ATLauncher'].filter(n=>!G[n]);if(faltan.length)s+=`<p class="note">Miré también ${faltan.join(', ')}: no tienen instancias acá.</p>`;
        if(st.op>=0){const x=I[st.op];s+=`<div class="set"><b>Traer los mundos</b><button class="lever ${st.trW?'on':''}" data-tr="trW" aria-label="Traer los mundos"></button><p>${x.mundos?`${x.mundos} ${x.mundos>1?'mundos':'mundo'}. Se copian; el original queda donde está.`:'No tiene mundos.'}</p></div>
          <div class="set"><b>Traer teclas y opciones</b><button class="lever ${st.trO?'on':''}" data-tr="trO" aria-label="Traer teclas y opciones"></button><p>Brillo, sonido, teclas y la lista de servers.</p></div>
          <label class="lbl" for="nm">Nombre de la casa</label><input class="in" id="nm" value="${esc(st.nm!=null?st.nm:x.nombre)}"><p class="tiny">Se copia a la carpeta de Treehouse. Del original no toco nada.</p>`}}
      s+=`<div class="foot"><button class="btn lamp" id="go" ${st.op>=0?'':'disabled'}>Traer y construir</button><button class="x" id="back">Volver</button></div>`}
    else if(st.src==='pack'){const P=preset.pack;s+=`<p class="lead">${madera} Adentro va <b>${esc(P.name)}</b>${P.mods?` (${P.mods} mods)`:''}.</p><label class="lbl" for="nm">Nombre de la casa</label><input class="in" id="nm" value="${esc(st.nm!=null?st.nm:P.name)}"><div class="foot"><button class="btn lamp" id="go">Construir</button><button class="x" data-close>Cancelar</button></div>`}
    el.innerHTML=s;el.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>{REAL.consulta=null;closePanel()});
    el.querySelectorAll('canvas[data-g]').forEach(c=>{c.width=10;c.height=10;c.getContext('2d').drawImage(glyph(c.dataset.g),0,0);if(c.closest('.found,.world'))c.style.cssText='width:30px;height:30px;image-rendering:pixelated'});
    const on=(s2,fn)=>{const b=el.querySelector(s2);if(b)b.onclick=fn};
    el.querySelectorAll('[data-src]').forEach(b=>b.onclick=()=>{st.src=b.dataset.src;if(st.src==='mundo')pedirVers();if(st.src==='otro'&&!st.imp)TH.invoke('importar_buscar').then(v=>{st.imp=v;if(el.isConnected)render()});render();const i2=el.querySelector('#lk');if(i2&&!COARSE)i2.focus()});
    el.querySelectorAll('[data-w]').forEach(b=>b.onclick=()=>{st.world=b.dataset.w;render()});
    el.querySelectorAll('[data-cg]').forEach(b=>b.onclick=()=>{st.cg=b.dataset.cg;render()});
    el.querySelectorAll('[data-op]').forEach(b=>b.onclick=()=>{st.op=+b.dataset.op;st.nm=null;render()});
    el.querySelectorAll('.lever[data-tr]').forEach(b=>{lever(b);b.addEventListener('click',()=>{st[b.dataset.tr]=b.classList.contains('on')})});
    on('#back',()=>{st.src=null;st.nm=null;render()});
    const nm=el.querySelector('#nm');if(nm)nm.oninput=()=>{st.nm=nm.value};
    const vv=el.querySelector('#vv');if(vv)vv.onchange=()=>{st.mc=vv.value;if(st.src==='mundo')pedirCarg();render()};
    const go=el.querySelector('#go');
    if(st.src==='link'){const lk=el.querySelector('#lk'),found=el.querySelector('#found');
      q.render=()=>{if(!el.isConnected||st.src!=='link')return;let v=lk.value.trim();
        if(!v){found.innerHTML='';go.disabled=true;return}
        if(/^treehouse:/i.test(v)){const f=deUnirse(v),ip=deIp(v);if(ip){st.src='ip';st.dir=ip;render();pingar();return}if(f)v=f;else{found.innerHTML='<p class="note">Ese link de Treehouse no es de una casa.</p>';go.disabled=true;return}}
        if(!/^ftp:\/\//i.test(v)){found.innerHTML=`<p class="note">Tiene que empezar con ftp:// o treehouse://</p>`;go.disabled=true;return}
        if(q.corriendo){found.innerHTML=`<div class="steps"><div class="stp now"><i></i>Preguntándole al servidor</div></div><p class="note">${esc(q.info||'Puede tardar unos segundos si la compu del dueño está lejos.')}</p>`;go.disabled=true;return}
        if(q.m){found.innerHTML=`<div class="found"><canvas width="10" height="10"></canvas><div><b>${esc(nombreDe(q.m))}</b><span>${esc(verTxt({minecraft:q.m.minecraft,cargador:q.m.cargador,instalada:true}))} · ${q.m.mods} mods${q.m.pirata?'':' · pide cuenta original'}</span></div></div>`;
          const c=found.querySelector('canvas');c.style.cssText='width:30px;height:30px;image-rendering:pixelated';c.getContext('2d').drawImage(glyph('link'),0,0);
          const puede=q.m.pirata||REAL.cuentas.cuentas.length>0;go.disabled=!puede;if(!puede)found.innerHTML+='<p class="note">Este servidor pide cuenta original: tocá tu personaje y entrá con Microsoft.</p>';return}
        found.innerHTML=q.err?`<div class="confirm"><p class="lead" style="margin:0">${esc(q.err)}</p></div>`:'';go.disabled=true};
      const real=()=>{const v=lk.value.trim();return deUnirse(v)||v};
      let tm=0;lk.oninput=()=>{clearTimeout(tm);q.m=null;q.err=null;q.render();const v=real();if(/^ftp:\/\/\S+/i.test(v))tm=setTimeout(()=>consultar(v),500)};
      on('#paste',async()=>{try{const t=await navigator.clipboard.readText();if(t){lk.value=t.trim();lk.oninput()}}catch(e){toast('Pegalo con Ctrl+V en el casillero.');lk.focus()}});
      if(preset.link&&!lk.value){lk.value=preset.link;preset.link=null;lk.oninput()}
      go.onclick=()=>{const enlace=real(),m=q.m;REAL.consulta=null;closePanel();
        armar(i,nombreDe(m),'server',async()=>{const c=await TH.invoke('casa_nueva',{enlace});return Object.assign(c,{nombre:m.nombre||c.nombre,minecraft:m.minecraft,cargador:m.cargador,direccion:m.direccion,mods:m.mods})})};
      if(!COARSE)lk.focus()}
    if(st.src==='ip'){const lk=el.querySelector('#lk');let tm=0;
      lk.oninput=()=>{st.dir=lk.value.trim();st.ping=null;go.disabled=!st.dir;clearTimeout(tm);if(st.dir)tm=setTimeout(pingar,700)};
      on('#ev',()=>{st.elegirVer=true;pedirVers();render()});
      if(st.ping&&!st.ping.prendido)pedirVers();
      go.onclick=()=>{const dir=st.dir,nombre=(st.nm||'').trim()||dir.split(':')[0],mc=st.elegirVer||(st.ping&&!st.ping.prendido)?st.mc:null;closePanel();REAL.consulta=null;
        armar(i,nombre,'server',()=>TH.invoke('casa_ip',{nombre,direccion:dir,minecraft:mc}))}}
    if(st.src==='mundo'&&st.world==='nuevo'&&go)go.onclick=()=>{const nombre=(st.nm||MUNDO_DEF()).trim()||MUNDO_DEF(),mc=st.mc,cg=st.cg;closePanel();
      armar(i,nombre,'solo',()=>TH.invoke('casa_mundo_nuevo',{nombre,minecraft:mc,cargador:cg}))};
    if(st.src==='mundo'&&st.world==='traer'){const traer=r=>{closePanel();traerMundo(i,r)};
      zonaSoltar(el,'#dz','Soltá la carpeta del mundo acá',null,p=>traer(p[0]),true);
      on('#zip',async()=>{const r=await elegir('El mundo en .zip','Mundo comprimido (*.zip)|*.zip').catch(()=>null);if(r)traer(r)})}
    if(st.src==='otro'&&go)go.onclick=()=>{const x=Object.assign({},st.imp[st.op]),nombre=(st.nm!=null?st.nm:x.nombre).trim()||x.nombre;x.nombre=nombre;const w=st.trW&&x.mundos>0,o=st.trO;closePanel();
      armar(i,nombre,'pack',()=>TH.invoke('importar_traer',{inst:x,mundos:w,opciones:o})).then(c=>{if(c)toast(`Traje ${x.mods} mods${w?` y ${x.mundos>1?x.mundos+' mundos':'el mundo'}`:''} de ${x.launcher}. El original quedó como estaba.`,6000)})};
    if(st.src==='pack'&&go)go.onclick=()=>{const nombre=(st.nm!=null?st.nm:preset.pack.name).trim()||preset.pack.name;closePanel();
      armar(i,nombre,'pack',()=>preset.pack.crear(nombre)).then(c=>{if(c&&preset.pack.listo)preset.pack.listo(c)})}};
  const pingar=async()=>{const d=st.dir;if(!d)return;st.pinging=true;render();let p=null;try{p=await TH.invoke('ping',{direccion:d})}catch(e){}
    if(st.dir!==d||!el.isConnected)return;st.pinging=false;st.ping=p||{prendido:false};render();const lk=el.querySelector('#lk');if(lk&&!COARSE){lk.focus();lk.setSelectionRange(lk.value.length,lk.value.length)}};
  if(st.src==='mundo')pedirVers();
  if(st.src==='ip'&&preset.ip){st.dir=preset.ip;pingar()}
  render()};

async function traerMundo(i,ruta){
  return armar(i,String(ruta).split(/[\\/]/).pop().replace(/\.zip$/i,''),'solo',async()=>{const r=await TH.invoke('mundo_traer',{ruta,id:null});
    const e=await TH.invoke('estado');const c=e.casas.find(x=>x.id===r.id);if(!c)throw 'No encuentro la casa nueva.';return c})}
// un .mrpack se arma como casa con sus mods
function traerPack(i,ruta){const n=String(ruta).split(/[\\/]/).pop().replace(/\.mrpack$/i,'');
  return armar(i,n,'pack',()=>TH.invoke('pack_importar',{ruta}))}

// lo que se suelta arriba del bosque
soltarSuelto=async p=>{const r=p[0],low=String(r).toLowerCase();
  if(low.endsWith('.mrpack')){traerPack(-1,r);return}
  if(low.endsWith('.png')){try{await skinDeArchivo(r)}catch(e){toast(String(e),5200)}return}
  if(low.endsWith('.zip')||!/\.[a-z0-9]{2,5}$/.test(low)){traerMundo(-1,r);return}
  toast('Eso no lo sé abrir: soltá un .mrpack, la carpeta o el .zip de un mundo, o el PNG de una skin.')};

/* links treehouse:// — los de invitar y los accesos del escritorio */
async function abrirEnlace(u){if(!u)return;u=String(u).trim();
  const j=/^treehouse:\/*jugar\/([^\s/?#]+)/i.exec(u);
  if(j){const id=decodeURIComponent(j[1]);let h=casaDe(id);
    if(!h){const k=REAL.sobran.findIndex(c=>c.id===id);if(k<0){toast('Esa casa ya no está en Treehouse.');return}
      const i=libre();if(i<0){openSobran();return}h=ponerCasa(REAL.sobran.splice(k,1)[0],i);pintarSobran()}
    focusTree(h.i);if(h.state==='built')launch(h);return}
  const f=deUnirse(u),ip=deIp(u);
  if(f){const ya=houses.find(h=>h.casa&&!h.casa.tipo&&h.th&&h.th.enlace===f);if(ya){focusTree(ya.i);openHouse(ya);return}openBuild(libre(),{link:f});return}
  if(ip){const ya=houses.find(h=>h.casa&&h.casa.tipo==='ip'&&String(h.casa.direccion).toLowerCase()===ip.toLowerCase());if(ya){focusTree(ya.i);openHouse(ya);return}openBuild(libre(),{ip});return}
  toast('Ese link de Treehouse no lo entiendo.')}
THEV.listen('enlace',()=>TH.invoke('enlace_pendiente').then(abrirEnlace))
