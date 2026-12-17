/* ---------- el personaje: cuentas de Microsoft, nombre y skin ---------- */
REAL.cuentas={elegida:'',puede:false,cuentas:[]};
meTip.innerHTML='<div class="t">ese sos vos<small>tocá para cambiar la skin o la cuenta</small></div>';
const cuentaEnUso=()=>REAL.cuentas.cuentas.find(x=>x.uuid===REAL.cuentas.elegida)||null;
const nombreEnUso=()=>{const a=cuentaEnUso();return a?a.nombre:REAL.jugador};
async function leerCuentas(){try{REAL.cuentas=await TH.invoke('cuentas')}catch(e){}return REAL.cuentas}
THEV.listen('copia',e=>{const p=e.payload||{},h=casaDe(p.casa);if(h&&h.th)h.th.copias=null;if(p.ok===false&&p.error)toast(`${h?h.name+': ':''}no pude guardar la copia del mundo (${p.error}).`,6000)});

// brazos finos (Alex): en las de 64×64 la franja x 54-55, y 20-31 del brazo derecho viene vacía
function brazosFinos(cv){if(cv.height<64)return false;const d=cv.getContext('2d').getImageData(54,20,2,12).data;for(let k=3;k<d.length;k+=4)if(d[k]!==0)return false;return true}
function cargarImagen(src){return new Promise((res,rej)=>{const i=new Image();i.onload=()=>res(i);i.onerror=()=>rej('No pude leer la imagen.');i.src=src})}
// pone una skin (data: URL) en el personaje y la deja guardada para las casas
async function usarSkin(url,opt={}){const img=await cargarImagen(url);
  if(img.width!==64||(img.height!==64&&img.height!==32))throw `Una skin mide 64×64 (esta mide ${img.width}×${img.height}).`;
  const cv=cnv(64);cv.getContext('2d').drawImage(img,0,0);const modelo=opt.modelo||(brazosFinos(cv)?'fino':'clasico');
  me.custom=cv;setSkin(-1);
  if(opt.soloVer)return modelo;
  await TH.invoke('skin_guardar',{png:url,ruta:null,modelo,nombre:opt.nombre||null});
  const n=await TH.invoke('skin_a_locales').catch(()=>0);
  const avisos=[`Brazos ${modelo==='fino'?'finos':'normales'}.`];
  if(opt.microsoft!==false&&cuentaEnUso()){try{await TH.invoke('skin_a_microsoft');avisos.push('También quedó en tu cuenta: la ven en cualquier server.')}catch(e){avisos.push(String(e))}}
  for(const h of houses){const c=h.casa;if(c&&!c.tipo&&c.instalada&&!(RUN[c.id]&&RUN[c.id].activo))TH.invoke('motor_skin',{casa:c.id,borrar:false}).catch(()=>{})}
  if(n)avisos.push(`En ${n>1?n+' casas tuyas':'tu casa'} se ve aunque juegues sin cuenta.`);
  toast(avisos.join(' '),6000);return modelo}
async function skinDeArchivo(ruta){const u=await TH.invoke('skin_de_archivo',{ruta});return usarSkin(u)}
// las de muestra del prototipo se pintan como un PNG de verdad
async function usarSkinPintada(j){const cv=paintSkin(SKINS[j]);setSkin(j);await TH.invoke('skin_guardar',{png:cv.toDataURL('image/png'),ruta:null,modelo:SKINS[j].modelo||'clasico',nombre:SKINS[j].name});
  TH.invoke('skin_a_locales').catch(()=>{});if(cuentaEnUso())TH.invoke('skin_a_microsoft').catch(e=>toast(String(e)))}
async function skinGuardada(){try{const s=await TH.invoke('skin_actual');if(s.png){const k=SKINS.findIndex(x=>x.name===s.nombre);if(k>=0)setSkin(k);else await usarSkin(s.png,{soloVer:true})}}catch(e){}}

// zona para soltar el PNG (o elegirlo); en la ventana de Treehouse soltar trae la ruta
skinDrop=function(dz,cb){dz.innerHTML=`<div class="drop" id="drop2" style="margin-top:10px">Arrastrá acá el PNG de tu skin (64×64)<br><small>o <label style="text-decoration:underline;cursor:pointer">elegilo<input type="file" accept="image/png" hidden id="fi"></label></small></div><p class="note">Brazos finos o normales se detectan solos.</p>`;
  const d=dz.querySelector('#drop2');
  soltarEn(d,async p=>{const r=p.find(x=>/\.png$/i.test(x));if(!r){toast('Tiene que ser un .png.');return}try{await skinDeArchivo(r);cb()}catch(e){toast(String(e),5200)}});
  dz.querySelector('#fi').onchange=e=>{const f=e.target.files[0];if(!f)return;const fr=new FileReader();fr.onload=async()=>{try{await usarSkin(fr.result);cb()}catch(x){toast(String(x),5200)}};fr.readAsDataURL(f)}};

/* entrar con Microsoft: código de dispositivo, así la contraseña nunca pasa por Treehouse */
openHola=function(opt){opt=opt||{};const el=openPanel('','hola',null);
  const st={step:'hola',k:0,cod:null,err:null,left:0,iv:null,nk:REAL.jugador||'',cid:''};
  const stop=()=>{clearInterval(st.iv);st.iv=null};
  const mmss=s=>`${Math.floor(s/60)}:${String(s%60).padStart(2,'0')}`;
  const top=(t,sub)=>`<div class="ph"><h2>${t}<small>${sub}</small></h2>${opt.primera?'':XBTN()}</div>`;
  const pedir=async()=>{st.step='code';st.cod=null;st.err=null;st.k=0;render();
    try{st.cod=await TH.invoke('cuenta_codigo')}catch(e){st.err=String(e)==='sin-client-id'?null:String(e);if(String(e)==='sin-client-id'){st.step='falta'}render();return}
    st.left=st.cod.vence;render();
    try{const a=await TH.invoke('cuenta_esperar',{device:st.cod.device,cada:st.cod.cada,vence:st.cod.vence});if(!el.isConnected)return;
      stop();st.k=5;st.cuenta=a;await leerCuentas();
      try{const u=await TH.invoke('cara',{nombre:a.nombre});if(u)await usarSkin(u,{soloVer:true,modelo:a.modelo})}catch(x){}
      st.step='yo';render()}
    catch(e){if(!el.isConnected)return;stop();st.err=String(e);render()}};
  const render=()=>{let s='';
    if(st.step==='hola')s=top(opt.add?'Otra cuenta':'Treehouse',opt.add?'se suma a la lista, no reemplaza':'la primera vez')+`<p class="lead">Para entrar a los servers que piden Minecraft original, con tu nombre y tu skin, Treehouse usa tu cuenta de Microsoft, la misma con la que compraste el juego.</p>
      <button class="btn lamp ms" id="ms"><canvas data-g="key"></canvas>Entrar con Microsoft</button>
      <p class="note">La contraseña la escribís en la página de Microsoft, no acá. Treehouse se queda con un permiso guardado y cifrado en tu compu, y lo sacás cuando quieras.</p>
      <div class="foot">${opt.add?'<button class="x" data-close>Cancelar</button>':'<button class="x" id="off">Jugar sin cuenta</button>'}</div>`;
    if(st.step==='falta')s=top('Entrar con Microsoft','todavía no se puede')+`<p class="lead">Para que Microsoft deje entrar, Treehouse tiene que estar registrado en Azure y Mojang tiene que aprobarlo. Eso todavía no está hecho.</p>
      <p class="note">Mientras tanto entrás con tu nombre a los servers que lo permiten (como los del launcher viejo) y a tus mundos.</p>
      <label class="lbl" for="cid">Si ya registraste la app, pegá acá el ID de aplicación</label><div class="row" style="flex-wrap:nowrap"><input class="in" id="cid" placeholder="xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx" autocomplete="off" spellcheck="false"><button class="btn" id="cidok">Guardar</button></div>
      <div class="foot"><button class="btn lamp" id="off">${opt.add?'Volver':'Seguir sin cuenta'}</button></div>`;
    if(st.step==='code'){const k=st.cod;s=top('Entrá con tu cuenta','paso 1 de 2');
      if(st.err)s+=`<div class="confirm"><p class="lead" style="margin:0 0 10px">${esc(st.err)}</p><div class="row"><button class="btn lamp" id="otra">Pedir otro código</button><button class="x" id="back">Volver</button></div></div>`;
      else if(!k)s+=`<div class="steps"><div class="stp now"><i></i>Pidiéndole un código a Microsoft</div></div>`;
      else s+=`<p class="lead">Abrí <b>${esc(String(k.web).replace(/^https?:\/\/(www\.)?/,''))}</b> en la compu o en el celular y poné este código:</p>
        <div class="dcode"><code>${esc(k.codigo)}</code><button class="btn" id="cpy">Copiar</button></div>
        <button class="btn lamp" id="web" style="width:100%">Abrir la página de Microsoft</button>
        <div class="steps" id="msst"><div class="stp now"><i></i>Esperando que pongas el código</div><div class="stp"><i></i>Cuenta de Microsoft, Xbox y tu perfil de Java</div></div><p class="tiny" id="left">El código vence en ${mmss(st.left)}</p>
        <div class="foot"><button class="x" id="back">Volver</button></div>`}
    if(st.step==='yo'){const a=st.cuenta;s=top(`Hola, ${esc(a.nombre)}`,'paso 2 de 2 · así te ven los demás')+`<span class="lbl">Skin</span><div class="skins"><button class="skin ${me.skin===-1?'on':''}" data-sk="-1"><canvas data-h="-1" width="8" height="8"></canvas>La de tu cuenta</button>${SKINS.map((k,j)=>`<button class="skin ${me.skin===j?'on':''}" data-sk="${j}"><canvas data-h="${j}" width="8" height="8"></canvas>${k.name}</button>`).join('')}<button class="skin add" id="addsk"><canvas data-g="plus"></canvas>Subir skin</button></div><div id="dz"></div>
      <p class="note">Si elegís otra, se cambia también en tu cuenta y la ven en cualquier server.</p><div class="set"><b>Nombre</b><span class="ro">${esc(a.nombre)}</span><p>Sale de tu perfil de Java. Se cambia en minecraft.net, una vez cada 30 días.</p></div>
      <div class="foot"><button class="btn lamp" id="fin">${opt.add?'Listo':'Ir al bosque'}</button></div>`}
    if(st.step==='nick')s=top('Sin cuenta','paso 2 de 2')+`<label class="lbl" for="nk">Nombre en el juego</label><input class="in" id="nk" maxlength="16" value="${esc(st.nk)}" placeholder="Como quieras" autocomplete="off"><p class="note" id="nkn">Entre 3 y 16: letras, números y _.</p>
      <span class="lbl">Skin</span><div class="skins">${SKINS.map((k,j)=>`<button class="skin ${me.skin===j?'on':''}" data-sk="${j}"><canvas data-h="${j}" width="8" height="8"></canvas>${k.name}</button>`).join('')}${me.custom?`<button class="skin ${me.skin===-1?'on':''}" data-sk="-1"><canvas data-h="-1" width="8" height="8"></canvas>Subida</button>`:''}<button class="skin add" id="addsk"><canvas data-g="plus"></canvas>Subir skin</button></div><div id="dz"></div>
      <p class="note">Sin cuenta entrás a tus mundos y a los servers que lo permiten. Tu skin la ven tus amigos en las casas del grupo.</p>
      <div class="foot"><button class="btn lamp" id="fin" ${okNombre(st.nk)?'':'disabled'}>Ir al bosque</button><button class="x" id="back">Volver</button></div>`;
    el.innerHTML=s;el.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>{stop();closePanel()});
    el.querySelectorAll('canvas[data-g]').forEach(c=>{c.width=10;c.height=10;c.getContext('2d').drawImage(glyph(c.dataset.g),0,0)});
    el.querySelectorAll('canvas[data-h]').forEach(c=>{const j=+c.dataset.h;const sk=j<0?me.custom:paintSkin(SKINS[j]);if(sk)c.getContext('2d').drawImage(headCanvas(sk),0,0)});
    const on=(q,fn)=>{const b=el.querySelector(q);if(b)b.onclick=fn};
    on('#ms',pedir);on('#otra',pedir);
    on('#off',()=>{stop();if(opt.add){openMe();return}st.step='nick';render();const n=el.querySelector('#nk');if(n&&!COARSE)n.focus()});
    on('#cidok',async()=>{const v=el.querySelector('#cid').value.trim();if(!/^[0-9a-f-]{36}$/i.test(v)){toast('Un ID de aplicación es tipo 1a2b3c4d-… (36 letras y números).');return}
      await TH.invoke('ajuste_guardar',{clave:'microsoftClientId',valor:v});await leerCuentas();st.step='hola';render();toast('Guardado. Probá entrar.')});
    on('#back',()=>{stop();st.step='hola';st.err=null;render()});
    on('#cpy',()=>copiar(st.cod.codigo,'Código copiado.'));
    on('#web',()=>TH.invoke('abrir_carpeta',{ruta:st.cod.web}));
    if(st.step==='code'&&st.cod&&!st.err&&!st.iv)st.iv=setInterval(()=>{if(!el.isConnected||st.step!=='code'){stop();return}st.left=Math.max(0,st.left-1);const t=el.querySelector('#left');if(t)t.textContent=st.left?`El código vence en ${mmss(st.left)}`:'Se venció: pedí otro.'},1000);
    el.querySelectorAll('[data-sk]').forEach(b=>b.onclick=async()=>{const j=+b.dataset.sk;if(j<0){if(me.custom)setSkin(-1)}else await usarSkinPintada(j).catch(e=>toast(String(e)));render()});
    on('#addsk',()=>skinDrop(el.querySelector('#dz'),render));
    const nk=el.querySelector('#nk');if(nk){nk.oninput=()=>{st.nk=nk.value.trim();const ok=okNombre(st.nk);el.querySelector('#fin').disabled=!ok;
      const n=el.querySelector('#nkn');n.textContent=!st.nk||ok?'Entre 3 y 16: letras, números y _.':st.nk.length<3?'Uno más corto que 3 no lo acepta el juego.':'Solo letras sin tilde, números y _.';n.classList.toggle('nmerr',!!st.nk&&!ok)};
      nk.onkeydown=e=>{if(e.key==='Enter'&&okNombre(st.nk))el.querySelector('#fin').onclick()}}
    on('#fin',async()=>{stop();
      if(st.step==='nick'){await guardarNombre(st.nk);await TH.invoke('cuenta_elegir',{uuid:''}).catch(()=>{});await leerCuentas()}
      else if(me.skin===-1&&me.custom&&st.cuenta){/* la de la cuenta: ya está en Microsoft; se guarda para las casas sin cuenta */TH.invoke('skin_guardar',{png:me.custom.toDataURL('image/png'),ruta:null,modelo:st.cuenta.modelo||'clasico',nombre:null}).then(()=>TH.invoke('skin_a_locales')).catch(()=>{});
        if(!REAL.jugador)await guardarNombre(st.cuenta.nombre)}
      if(opt.add){openMe();toast(`Listo, ahora jugás como ${nombreEnUso()}.`)}else{closePanel();if(!houses.some(h=>h.casa))forestTip()}})};
  render()};
const pedirNombre=()=>openHola({primera:true});firstRun=pedirNombre;

/* menú del personaje */
openMe=function(){const el=openPanel('','','me');meTip.classList.add('off');let sacar=null,upd=REAL.upd||null;
  const render=()=>{const C=REAL.cuentas,a=cuentaEnUso();
    let s=head(esc(nombreEnUso()||'Sin nombre'),a?'tu personaje · cuenta de Microsoft':'tu personaje · sin cuenta');
    s+=`<span class="lbl">Cuentas</span><div class="accts">${C.cuentas.map(x=>`<div class="acc ${x.uuid===C.elegida?'on':''}"><span><b>${esc(x.nombre)}</b><small>Microsoft · Minecraft Java</small></span>${x.uuid===C.elegida?'<small class="now">en uso</small>':`<button class="x" data-use="${esc(x.uuid)}">Usar</button>`}<button class="x" data-out="${esc(x.uuid)}" aria-label="Sacar ${esc(x.nombre)}">Sacar</button></div>`).join('')}
      <div class="acc ${!a?'on':''}"><span><b>${esc(REAL.jugador||'Sin nombre')}</b><small>sin cuenta: tus mundos y los servers que lo permiten</small></span>${!a?'<small class="now">en uso</small>':'<button class="x" data-use="">Usar</button>'}</div></div>
      <div class="row" style="margin-top:8px"><button class="x" id="addacc">${C.cuentas.length?'Agregar otra cuenta':'Entrar con Microsoft'}</button></div><div id="outcf"></div>`;
    s+=`<span class="lbl">Tu skin</span><div class="skins">${SKINS.map((k,j)=>`<button class="skin ${me.skin===j?'on':''}" data-sk="${j}"><canvas data-h="${j}" width="8" height="8"></canvas>${k.name}</button>`).join('')}${me.custom?`<button class="skin ${me.skin===-1?'on':''}" data-sk="-1"><canvas data-h="-1" width="8" height="8"></canvas>${a?'La de tu cuenta':'Subida'}</button>`:''}<button class="skin add" id="addsk"><canvas data-g="plus"></canvas>Subir skin</button></div><div id="dz"></div>
      <p class="note">${a?'Si la cambiás, se cambia también en tu cuenta de Microsoft.':'Sin cuenta de Microsoft, tu skin la ven tus amigos en las casas del grupo.'}</p>`;
    s+=`<label class="lbl" for="pn">Nombre ${a?'para los servers sin cuenta':'en el juego'}</label><input class="in" id="pn" value="${esc(REAL.jugador)}" maxlength="16" autocomplete="off"><p class="note" id="pnn">Entre 3 y 16: letras, números y _. Si lo cambiás, en los servidores sos otro jugador y empezás de cero.</p>
      <span class="lbl">Hora del bosque</span><div class="seg" id="hora">${[['auto','La de afuera'],['0','Mediodía'],['1','Tarde'],['2','Noche']].map(([v,t])=>`<button data-h2="${v}" class="${env.mode===v?'on':''}">${t}</button>`).join('')}</div>
      <div class="set"><b>Animaciones</b><button class="lever ${ANIM==='on'?'on':''}" id="anim" aria-label="Animaciones"></button><p>${ANIM==='on'?'Bajar al taller, casas que se construyen, carteles que se mueven.':'Apagadas: todo cambia de golpe.'}</p></div>
      <div class="set"><b>Avisarme cuando entra un amigo</b><button class="lever ${REAL.avisos?'on':''}" id="fjall" aria-label="Avisarme cuando entra un amigo"></button><p>Un cartel arriba, mientras Treehouse está abierto. Cada casa se puede callar aparte.</p></div>
      <div class="set"><b>Correrme mientras jugás</b><button class="lever ${REAL.esconder!==false?'on':''}" id="esc2" aria-label="Correrme mientras jugás"></button><p>Cuando abre Minecraft, Treehouse se minimiza y deja de dibujar el bosque, así no le saca nada al juego. Cuando lo cerrás, vuelve.</p></div>
      <div class="set"><b>Tiempo jugado</b><p>${(t=>t>=60?`${durTxt(t)} entre todas tus casas, desde que Treehouse lleva la cuenta.`:'Todavía nada anotado: la cuenta arranca la próxima vez que juegues.')(houses.reduce((a,h)=>a+(h.casa?+prefDe(h.casa,'jugado',0):0),0))}</p></div>
      <div class="set"><b>Tu compu</b><p><b>${esc(DEV.gpu)}</b>, ${REAL.ram} GB de RAM. Con esto calculo FPS y memoria.</p></div>`;
    s+=`<div class="set"><b>Treehouse ${esc(REAL.version||'')}</b><button class="btn dim" id="upd" ${upd&&upd.busy?'disabled':''}>${upd&&upd.version?'Actualizar':'Buscar versión nueva'}</button><p id="updt">${updTxt(upd)}</p></div><div id="updst"></div>`;
    el.innerHTML=s;el.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>closePanel());
    el.querySelectorAll('canvas[data-h]').forEach(c=>{const j=+c.dataset.h;const sk=j<0?me.custom:paintSkin(SKINS[j]);if(sk)c.getContext('2d').drawImage(headCanvas(sk),0,0)});
    el.querySelectorAll('canvas[data-g]').forEach(c=>{c.width=10;c.height=10;c.getContext('2d').drawImage(glyph(c.dataset.g),0,0)});
    const on=(q,fn)=>{const b=el.querySelector(q);if(b)b.onclick=fn};
    el.querySelectorAll('[data-sk]').forEach(b=>b.onclick=async()=>{const j=+b.dataset.sk;if(j<0){if(me.custom){setSkin(-1);await TH.invoke('skin_guardar',{png:me.custom.toDataURL('image/png'),ruta:null,modelo:brazosFinos(me.custom)?'fino':'clasico',nombre:null}).catch(()=>{})}}else await usarSkinPintada(j).catch(e=>toast(String(e)));render()});
    on('#addsk',()=>skinDrop(el.querySelector('#dz'),render));
    el.querySelectorAll('[data-use]').forEach(b=>b.onclick=async()=>{try{await TH.invoke('cuenta_elegir',{uuid:b.dataset.use});await leerCuentas();const x=cuentaEnUso();
      if(x){const u=await TH.invoke('cara',{nombre:x.nombre}).catch(()=>null);if(u)await usarSkin(u,{soloVer:true,modelo:x.modelo}).catch(()=>{})}else await skinGuardada();
      render();toast(`Ahora jugás como ${nombreEnUso()}.`)}catch(e){toast(String(e))}});
    el.querySelectorAll('[data-out]').forEach(b=>b.onclick=()=>{const x=REAL.cuentas.cuentas.find(y=>y.uuid===b.dataset.out);const cf=el.querySelector('#outcf');
      cf.innerHTML=`<div class="confirm"><b>¿Sacamos ${esc(x.nombre)}?</b><p class="lead" style="margin:6px 0 10px">Se borra el permiso guardado en esta compu. Las casas y los mundos quedan.</p><div class="row"><button class="btn" id="oy">Sí, sacarla</button><button class="x" id="on2">No</button></div></div>`;
      cf.querySelector('#oy').onclick=async()=>{await TH.invoke('cuenta_sacar',{uuid:x.uuid}).catch(e=>toast(String(e)));await leerCuentas();render();toast(`Listo. Ahora jugás como ${nombreEnUso()}.`)};cf.querySelector('#on2').onclick=()=>{cf.innerHTML=''}});
    on('#addacc',()=>openHola({add:true}));
    el.querySelectorAll('[data-h2]').forEach(b=>b.onclick=()=>{env.mode=b.dataset.h2;render()});
    el.querySelector('#anim').onclick=()=>{setAnim(ANIM==='on'?'off':'on');render()};
    const fj=el.querySelector('#fjall');lever(fj);fj.addEventListener('click',()=>{REAL.avisos=fj.classList.contains('on');TH.invoke('ajuste_guardar',{clave:'avisos',valor:REAL.avisos})});
    const es=el.querySelector('#esc2');lever(es);es.addEventListener('click',()=>{REAL.esconder=es.classList.contains('on');TH.invoke('ajuste_guardar',{clave:'esconder',valor:REAL.esconder})});
    const pn=el.querySelector('#pn'),nn=el.querySelector('#pnn');
    pn.onchange=()=>{const v=pn.value.trim();if(okNombre(v)&&v!==REAL.jugador){guardarNombre(v);toast(`Listo, en los servers sin cuenta entrás como ${v}.`);render()}};
    pn.oninput=()=>{const v=pn.value.trim(),ok=okNombre(v);nn.classList.toggle('nmerr',!!v&&!ok);if(!ok&&v)nn.textContent=v.length<3?'Uno más corto que 3 no lo acepta el juego.':'Solo letras sin tilde, números y _.'};
    on('#upd',async()=>{if(upd&&upd.version){instalarVersion(el);return}upd={busy:true};render();upd=await buscarVersion();REAL.upd=upd;if(el.isConnected)render()})};
  render()};

/* Treehouse nuevo: firmado, desde GitHub Releases */
function updTxt(u){if(!u)return 'Se actualiza sola desde GitHub, firmada.';if(u.busy)return 'Fijándome…';if(u.error==='sin-repo')return 'Todavía no hay de dónde bajar versiones nuevas: falta el repositorio de GitHub de Treehouse.';
  if(u.error)return esc(u.error);if(u.version)return `Hay una nueva: la ${esc(u.version)}.${u.notas?' '+esc(String(u.notas).slice(0,240)):''}`;return 'Tenés la última.'}
async function buscarVersion(){try{const v=await TH.invoke('buscar_actualizacion');return v?v:{ultima:true}}catch(e){return {error:String(e)}}}
async function instalarVersion(el){const box=el.querySelector('#updst');const b=el.querySelector('#upd');if(b)b.disabled=true;
  box.innerHTML=`<div class="steps"><div class="stp now"><i></i>Bajando la ${esc(REAL.upd.version)}</div><div class="stp"><i></i>Revisando la firma</div><div class="stp"><i></i>Se reinicia sola</div></div><div class="th-bar"><i id="updbar" style="width:0"></i></div>`;
  const un=await THEV.listen('actualizando',e=>{const p=e.payload||{},f=p.total?p.bajado/p.total:0,i=el.querySelector('#updbar');if(i)i.style.width=(f*100).toFixed(1)+'%'});
  try{await TH.invoke('instalar_actualizacion')}catch(e){un();box.innerHTML=`<p class="note">${esc(e)}</p>`;if(b)b.disabled=false}}
// Treehouse nueva: en Windows se instala sola tras una cuenta de 15 s (con "Ahora no"); en Linux pide la clave, así que solo avisa.
// Nunca con el juego abierto o una casa andando: espera a que termine.
async function avisoVersion(){const u=await buscarVersion();REAL.upd=u;if(!u.version)return;
  if(document.getElementById('thUpd'))return;
  const ocupado=()=>Object.values(RUN).some(r=>r.activo);
  if(ocupado()){setTimeout(avisoVersion,120e3);return}
  let auto=/Windows/.test(navigator.userAgent);
  const el=document.createElement('div');el.id='thUpd';el.className='board th-muestra';el.setAttribute('role','status');
  let n=15,iv=null,bajando=false;const fin=()=>{clearInterval(iv);el.remove();removeEventListener('pointerdown',parar,true);removeEventListener('keydown',parar,true)};
  // si estás haciendo algo, no te reinicio en el medio: queda el botón
  const parar=e=>{if(!auto||el.contains(e.target))return;auto=false;clearInterval(iv);pint()};addEventListener('pointerdown',parar,true);addEventListener('keydown',parar,true);
  const nota=u.notas?String(u.notas).trim():'';
  const pint=()=>{if(bajando)return;
    el.innerHTML=`<b>Treehouse ${esc(u.version)}</b> ya salió.${nota?` ${esc(nota.length>150?nota.slice(0,147)+'…':nota)}`:''}<br>${auto?`Me actualizo en <b>${n}</b> s: se cierra y vuelve sola. `:''}<button class="lnkb" type="button" id="uya">${auto?'Ahora':'Actualizar'}</button> · <button class="lnkb" type="button" id="uno">Ahora no</button>`;
    el.querySelector('#uya').onclick=instalar;el.querySelector('#uno').onclick=fin};
  const instalar=async()=>{if(ocupado()){fin();setTimeout(avisoVersion,120e3);return}
    clearInterval(iv);bajando=true;
    try{localStorage.setItem('th_novedades',JSON.stringify({version:u.version,notas:nota}))}catch(e){}
    el.innerHTML=`Bajando Treehouse ${esc(u.version)}… <span id="updpc">0%</span>`;
    const un=await THEV.listen('actualizando',e=>{const p=e.payload||{},x=el.querySelector('#updpc');if(p.total)barra(p.bajado/p.total);if(x&&p.total)x.textContent=Math.round(p.bajado/p.total*100)+'%'});
    try{await TH.invoke('instalar_actualizacion')}catch(e){un();bajando=false;el.innerHTML=`No pude actualizar: ${esc(e)} <button class="lnkb" type="button">Cerrar</button>`;el.querySelector('button').onclick=fin}};
  pint();document.body.appendChild(el);
  if(auto)iv=setInterval(()=>{if(ocupado()){fin();setTimeout(avisoVersion,120e3);return}if(--n<=0){instalar();return}pint()},1000)}
// después de actualizarse: qué trae la versión nueva (una sola vez)
async function novedadesVersion(){let g=null;try{g=JSON.parse(localStorage.getItem('th_novedades')||'null')}catch(e){}
  if(!g)return;let v='';try{v=(await TH.invoke('ajustes')).version}catch(e){return}
  if(String(g.version)!==String(v))return;try{localStorage.removeItem('th_novedades')}catch(e){}
  toast(`Treehouse se actualizó a la ${v}.${g.notas?' '+g.notas:''}`,12000)}
