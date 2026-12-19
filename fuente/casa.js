/* ---------- la casa de verdad: mods, texturas, copias, fotos, arreglos ---------- */
const FS=p=>TH.convertFileSrc(String(p));
const MR=(ruta,cuerpo)=>TH.invoke('modrinth_pedir',{ruta,cuerpo:cuerpo||null});
const MES=['ene','feb','mar','abr','may','jun','jul','ago','sep','oct','nov','dic'];
function cuando(ms){if(!ms)return '';const d=new Date(+ms),h=new Date();
  const n=Math.round((new Date(h.getFullYear(),h.getMonth(),h.getDate())-new Date(d.getFullYear(),d.getMonth(),d.getDate()))/864e5);
  if(n<=0)return 'hoy';if(n===1)return 'ayer';if(n<7)return `hace ${n} días`;
  return `${d.getDate()} ${MES[d.getMonth()]}${d.getFullYear()!==h.getFullYear()?' '+d.getFullYear():''}`}
const hora=ms=>{const d=new Date(+ms);return `${d.getHours()}:${String(d.getMinutes()).padStart(2,'0')}`};
const jugaste=ms=>{if(!ms)return 'todavía sin jugar';const c=cuando(ms);return 'jugaste '+(/^\d/.test(c)?'el '+c:c)};
const tipoDe=c=>c.tipo||'ftp';
const conMundo=c=>c.tipo==='mundo'||c.tipo==='pack';
const cargadorDe=c=>String(c.cargador||'').toLowerCase().replace(/\s.*/,'');
const prefDe=(c,k,def)=>c.prefs&&c.prefs[k]!=null?c.prefs[k]:def;
function ponerPref(c,k,v){if(!c.prefs||typeof c.prefs!=='object')c.prefs={};c.prefs[k]=v;return TH.invoke('casa_pref',{id:c.id,clave:k,valor:v}).catch(e=>toast(String(e)))}
const copiar=(t,ok)=>{try{navigator.clipboard.writeText(t).then(()=>toast(ok||'Copiado.'),()=>toast('No pude copiarlo: seleccionalo y copialo a mano.'))}catch(e){toast('No pude copiarlo: seleccionalo y copialo a mano.')}};
const b64url=s=>btoa(unescape(encodeURIComponent(s))).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'');
{const st=document.createElement('style');st.textContent=`
.cover img,.phgrid img,.phbig img{width:100%;height:auto;aspect-ratio:16/9;object-fit:cover;display:block;max-width:100%}
.ur img,.rp img,.mr img{width:28px;height:28px;image-rendering:pixelated;object-fit:cover}
.mlist{display:flex;flex-direction:column;gap:2px;margin-top:6px;max-height:260px;overflow:auto}
.mlist div{display:flex;justify-content:space-between;gap:10px;font-size:13px;color:var(--on-wood);padding:3px 2px}
.mlist small{color:var(--on-wood-soft);white-space:nowrap}.mlist .off{opacity:.55}
details.th-det{margin-top:12px}details.th-det summary{cursor:pointer;color:var(--on-wood-soft);font-size:13.5px}
.mr{display:grid;grid-template-columns:28px minmax(0,1fr) auto;gap:10px;align-items:center;background:rgba(20,12,6,.28);padding:6px 8px}
.mr b{display:block;font-size:14px;color:var(--on-wood)}.mr small{display:block;font-size:12px;color:var(--on-wood-soft);line-height:1.3}
.mrs{display:flex;flex-direction:column;gap:4px;margin-top:8px}
.face canvas.sin{opacity:.7}
.fix small{display:block;color:var(--on-wood-soft);font-size:12px;margin-top:2px}
.cpk{background:rgba(20,12,6,.28);padding:6px 10px;margin-top:6px}.cpk b{font-size:13px;color:var(--on-wood)}.cpk p{margin:2px 0 0;font-size:12.5px;color:var(--on-wood-soft);line-height:1.4}
.chks{display:flex;flex-direction:column;gap:6px;margin-top:8px}
.chk{display:grid;grid-template-columns:12px minmax(0,1fr) auto;gap:10px;align-items:center;background:rgba(20,12,6,.28);padding:8px 10px;border-left:4px solid var(--moss)}
.chk i{width:12px;height:12px;background:var(--moss);box-shadow:inset -2px -2px 0 rgba(0,0,0,.3)}
.chk.aviso{border-left-color:var(--lamp)}.chk.aviso i{background:var(--lamp)}
.chk.mal{border-left-color:var(--red-ink)}.chk.mal i{background:var(--red-ink)}
.chk b{display:block;font-size:14px;color:var(--on-wood)}.chk p{margin:2px 0 0;font-size:12.5px;color:var(--on-wood-soft);line-height:1.35}
.chk .btn{white-space:nowrap;font-size:13px;padding:6px 10px}
@media (max-width:520px){.chk{grid-template-columns:12px minmax(0,1fr)}.chk .btn{grid-column:2}}
`;document.head.appendChild(st)}

// soltar archivos encima de la ventana: Tauri da las rutas; cada pantalla dice qué hace con ellas
const SOLTAR={fn:null,zona:null};
function soltarEn(zona,fn){SOLTAR.zona=zona;SOLTAR.fn=fn}
let soltarSuelto=()=>toast('Abrí una casa, el personaje o el taller y soltalo ahí.');
THEV.listen('tauri://drag-enter',()=>{const z=SOLTAR.zona;if(z&&z.isConnected)z.classList.add('over')});
THEV.listen('tauri://drag-leave',()=>{const z=SOLTAR.zona;if(z)z.classList.remove('over')});
THEV.listen('tauri://drag-drop',e=>{const z=SOLTAR.zona;if(z)z.classList.remove('over');const p=(e.payload&&e.payload.paths)||[];if(!p.length)return;
  if(SOLTAR.fn&&z&&z.isConnected){SOLTAR.fn(p);return}soltarSuelto(p)});
const elegir=(titulo,filtro,carpeta=false)=>TH.invoke('elegir',{titulo,filtro:filtro||null,carpeta});
// una zona para soltar con su botón de buscar; fn recibe la lista de rutas
function zonaSoltar(el,sel,txt,filtro,fn,carpeta=false){const box=el.querySelector(sel);if(!box)return;
  box.innerHTML=`<div class="drop">${txt}<br><small><button class="lnkb" type="button">o buscalo en la compu</button></small></div>`;
  const d=box.querySelector('.drop');soltarEn(d,fn);
  d.querySelector('button').onclick=async()=>{const r=await elegir(txt,filtro,carpeta).catch(()=>null);if(r)fn([r])}}

// FPS de los shaders: medidos a ojo en una GTX 1060 a 1080p (bajo, medio, alto); fpsEst los escala con la placa
const SH_FPS=[[/makeup/i,[118,92,70]],[/complementary/i,[74,52,34]],[/bsl/i,[63,44,29]],[/bliss/i,[36,24,15]],[/sildur.*(enhanced|vibrant|extreme)/i,[48,34,22]],[/sildur/i,[90,70,52]],
  [/solas/i,[40,28,18]],[/rethinking/i,[34,22,14]],[/photon/i,[45,32,20]],[/seus|sues/i,[38,26,16]],[/chocapic/i,[70,50,32]],[/kappa/i,[95,72,52]],[/super ?duper/i,[105,80,60]],[/vanilla ?plus|vanillaplus/i,[120,100,80]],[/nostalgia/i,[60,44,30]]];
const fpsDe=n=>{const m=SH_FPS.find(([r])=>r.test(n));return m?m[1]:[60,42,28]};
const shLindo=n=>String(n).replace(/\.zip$/i,'').replace(/[_+]/g,' ').replace(/\s+/g,' ').trim();

/* caras: la skin de cada uno sale de Mojang (si no es cuenta original, una pintada con su nombre) */
const CARAS={};
function caraDe(n){if(CARAS[n])return CARAS[n];
  const r=mulberry([...n].reduce((a,ch)=>a*31+ch.charCodeAt(0)>>>0,7)),pick=a=>a[(r()*a.length)|0];
  const piel=pick([['#c99d77','#b0845f'],['#e3b48c','#c9996f'],['#8d5b3e','#774a31'],['#f0c8a0','#d8ad84']]),pelo=pick([['#3a281b','#2b1d13'],['#d2b25c','#b39441'],['#1d1814','#120f0c'],['#8a4a2a','#6e3a20']]),rem=pick([['#4a6f86','#3b596c'],['#3e7a5e','#30614a'],['#c9b04a','#a8913a'],['#8c3b34','#6e2c26']]);
  const sk=paintSkin({id:n,skin:piel[0],skinD:piel[1],hair:pelo[0],hairD:pelo[1],iris:'#3a5a78',shirt:rem[0],shirtD:rem[1],pants:'#2f3340',pantsD:'#252833',shoe:'#3f2f22'});
  const o=CARAS[n]={skin:sk,head:headCanvas(sk),pintada:true};
  TH.invoke('cara',{nombre:n}).then(u=>{if(!u)return;const img=new Image();img.onload=()=>{const c=cnv(64);c.getContext('2d').drawImage(img,0,0);o.skin=c;o.head=headCanvas(c);o.pintada=false;
    document.querySelectorAll('canvas[data-cara]').forEach(cv=>{if(cv.dataset.cara===n)pintarCara(cv)})};img.src=u}).catch(()=>{});
  return o}
function pintarCara(cv){const o=caraDe(cv.dataset.cara),g=cv.getContext('2d');g.clearRect(0,0,8,8);g.drawImage(o.head,0,0);cv.classList.toggle('sin',o.pintada)}
// las siluetas de las ventanas: una por cada uno que está adentro
{const P=Object.getPrototypeOf(houses[0]);
  P.setFaces=function(list){this.faces=list.map(n=>({name:n}));this.winMats=null;
    for(const it of this.items||[])if(it.b.t==='win')it.o.material=this.winMat(it.b.w)}}

// lo último que cambió el dueño en el pack (entre las dos últimas fotos de la carpeta de mods)
function resumenCambios(K){if(!K)return'';const p=[];if(K.entraron.length)p.push(`${K.entraron.length} ${K.entraron.length>1?'mods nuevos':'mod nuevo'}`);
  if(K.cambiaron.length)p.push(`${K.cambiaron.length} ${K.cambiaron.length>1?'actualizados':'actualizado'}`);if(K.salieron.length)p.push(`${K.salieron.length} ${K.salieron.length>1?'sacados':'sacado'}`);return p.join(', ')}
function cambiosPack(K){if(!K||K.error||!(K.entraron.length+K.salieron.length+K.cambiaron.length))return'';
  const L=(t,a,f)=>a.length?`<div class="cpk"><b>${t}</b><p>${a.slice(0,30).map(f).join(', ')}${a.length>30?` y ${a.length-30} más`:''}</p></div>`:'';
  return`<span class="lbl">Lo último que cambió el dueño · ${cuando(K.fecha)}</span><p class="tiny">${esc(resumenCambios(K))}.</p>`+
    L('Nuevos',K.entraron,esc)+L('Actualizados',K.cambiaron,x=>esc(x.nombre))+L('Sacados',K.salieron,esc)}
/* la pantalla de la casa */
openHouse=function(h){if(!h.casa)return;const c=h.casa,el=openPanel('','','house'),X=h.th||(h.th={});
  let tab='main',cfg=null,cambiarLink=false,big=null,ocupado=false;
  const vivo=()=>el.isConnected&&panel===el;
  const cargar=(k,cmd,args)=>TH.invoke(cmd,Object.assign({id:c.id},args||{})).then(v=>{X[k]=v},e=>{X[k]={error:String(e)}}).then(()=>{if(vivo())render()});
  const local=!!c.tipo,servidor=!c.tipo,r0=()=>RUN[c.id];
  REAL.casaAbierta=h;REAL.casaRender=()=>render();
  cargar('fotos','casa_fotos');
  if(servidor||c.tipo==='ip')cargar('tiempos','casa_tiempos');
  if(conMundo(c))cargar('mundo','casa_mundo_info');
  if(local&&(!X.novT||Date.now()-X.novT>18e5)){X.novT=Date.now();X.nov=undefined;cargar('nov','casa_novedades')}
  const sub=()=>{if(c.tipo==='mundo'){const m=X.mundo;return m&&m.dia?`Día ${m.dia} · ${jugaste(m.ultima)}`:'mundo propio · '+esc(h.ver||'')}return esc(h.ver||'')};
  const render=()=>{if(!vivo())return;let s=head(esc(h.name),sub());const r=r0();SOLTAR.zona=null;
    const fotos=X.fotos&&X.fotos.fotos||[];
    if(tab==='main'){
      if(fotos.length){const p=fotos.find(f=>f.archivo===X.fotos.portada)||fotos[0];s+=`<button class="cover" id="fotos2" aria-label="Ver las fotos"><img src="${esc(FS(p.ruta))}" alt=""><span>${fotos.length} ${fotos.length>1?'fotos':'foto'}</span></button>`}
      if(servidor||c.tipo==='ip'){
        if(h.online){const n=h.nombres||[];s+=`<p class="lead">${!h.jug?'Prendido. No hay nadie adentro.':`Prendido. Hay <b>${h.jug}${+h.slots>0?` de ${h.slots}`:''}</b> adentro${n.length?'.':', pero el servidor no dice quiénes.'}`}</p>`;
          if(n.length)s+=`<div class="faces">${n.slice(0,12).map(x=>`<span class="face"><canvas data-cara="${esc(x)}" width="8" height="8"></canvas>${esc(x)}</span>`).join('')}</div>`}
        else if(h.calor)s+=`<p class="lead"><b>Descansando por calor.</b> La compu del servidor se calentó y el panel apagó el servidor guardando todo, para que no se corte de golpe. Vuelve solo cuando se enfría; si subís a jugar, Treehouse espera y entra solo.</p>`;
        else if(h.dormido)s+=`<p class="lead">Durmiendo, porque no hay nadie. <b>Se prende solo cuando subís a jugar</b>: tarda ${X.tiempos&&X.tiempos.arranqueSeg?`unos ${Math.max(1,Math.round(X.tiempos.arranqueSeg/60))} minutos`:'unos minutos'}, y Treehouse abre el juego para que termine de cargar justo cuando prende.</p>${h.despertando?`<p class="okline">Lo desperté hace ${Math.max(1,Math.round((Date.now()-h.despertando)/60e3))} min: te aviso cuando esté prendido.</p>`:'<button class="x" id="wake">Despertarlo ahora</button><p class="tiny">Así va prendiendo mientras hacés otra cosa; te aviso cuando esté listo.</p>'}`;
        else s+=`<p class="lead">${c.direccion?(servidor?'Apagado, o no contesta desde acá. Podés abrirlo igual: si la compu del dueño no está, uso lo que ya tenés.':'Apagado, o no contesta desde acá.'):'Todavía no sé la dirección del servidor.'}</p>`}
      else if(c.tipo==='mundo'){const m=X.mundo;s+=`<p class="lead">${m&&m.ultima?`${jugaste(m.ultima).replace(/^j/,'J')}. Vas por el día ${m.dia}${m.duro?', en extremo':''}.`:'Todavía no entraste: la primera vez se crea el mundo y queda guardado en la casa.'}</p>`}
      else s+=`<p class="lead">Un pack para jugar tus mundos${c.mods?` con ${c.mods} mods`:''}. ${X.mundo&&X.mundo.ultima?`El último: ${esc(X.mundo.nombre||X.mundo.carpeta)}, ${jugaste(X.mundo.ultima)}.`:''}</p>`;
      if(r&&r.activo&&r.accion!=='skin')s+=`<button class="btn lamp" id="ver" style="width:100%">${r.accion==='jugar'?'Ver cómo va':'Ver la obra'}</button>`;
      else s+=`<button class="btn lamp" id="play" style="width:100%">${c.tipo==='mundo'?'Entrar al mundo':'Subir a jugar'}</button>${c.instalada||local?'':'<p class="tiny">En esta compu falta bajar el pack: la primera vez tarda unos minutos.</p>'}`;
      const nv=X.nov&&X.nov.lista||[];
      if(nv.length)s+=`<button class="updnote" id="upd2"><b>${nv.length>1?`${nv.length} mods tienen`:'Un mod tiene'} versión nueva</b><span>Ver qué cambia</span></button>`;
      s+=`<p class="tiny">${servidor&&c.mods?`${c.mods} mods del dueño`:''}${servidor&&c.version?` · pack versión ${esc(c.version)}`:''}${c.importada&&!/^taller/.test(c.importada)&&servidor?' · traída del launcher viejo':''}${c.tipo==='ip'?esc(c.direccion):''}${h.online&&h.ms?` · conexión ${h.ms<80?'muy buena':h.ms<180?'buena':'lenta'} (${h.ms}&nbsp;ms)`:''}</p>`;
      {const jg=+prefDe(c,'jugado',0),ul=+prefDe(c,'ultima',0);
        if(jg||ul)s+=`<p class="tiny">${jg>=60?`Jugaste ${durTxt(jg)} en esta casa`:''}${jg>=60&&ul?' · ':''}${ul?`${jg>=60?'la':'La'} última vez: ${cuando(ul)}, ${hora(ul)}`:''}</p>`}
      s+=`<div class="links">${servidor||c.tipo==='ip'?'<button class="x" id="share">Invitar a un amigo</button>':''}<button class="x" id="fotos">Fotos</button>${conMundo(c)?'<button class="x" id="mundos">Mundos</button><button class="x" id="bak">Copias del mundo</button>':''}<button class="x" id="look">Texturas y shaders</button>${c.tipo==='ip'?'':'<button class="x" id="upd">Mods y versiones</button>'}<button class="x" id="cfg">Ajustes de la casa</button></div>`;
      s+=`<div class="links sec"><button class="x" id="chk">Revisar la casa</button><button class="x" id="fixes">Libro de arreglos</button>${c.carpetaJuego?'<button class="x" id="folder">Abrir la carpeta del juego</button>':''}</div>`}

    if(tab==='upd'){
      if(servidor)s+=`<p class="lead">Los mods de esta casa los elige el dueño del servidor. Cuando cambia el pack lo bajo solo, y guardo cómo estaba antes de cada cambio.</p><div class="set"><b>Bajar el pack nuevo en el fondo</b><button class="lever ${prefDe(c,'bajarSolo',true)?'on':''}" data-p="bajarSolo" aria-label="Bajar el pack nuevo en el fondo"></button><p>Con Treehouse abierto y sin nadie jugando, me fijo cada tanto si el dueño cambió el pack y lo bajo antes, así subir a jugar abre directo. Mientras jugás no bajo nada.</p></div>`+cambiosPack(X.camb);
      else{s+=`<p class="lead">Antes de cambiar algo guardo cómo estaba la casa. Si después anda mal, volvés con un toque.${conMundo(c)?' El mundo no se toca.':''}</p>`;
        const N=X.nov;
        if(N===undefined)s+=`<div class="steps"><div class="stp now"><i></i>Buscando versiones nuevas en Modrinth</div></div>`;
        else if(N.error)s+=`<p class="note">No pude preguntarle a Modrinth: ${esc(N.error)}</p>`;
        else if(!N.lista.length)s+=`<p class="okline">Todo al día para ${esc(verTxt({minecraft:c.minecraft,cargador:c.cargador,instalada:true}))}.</p>`;
        else{const sel=N.lista.filter(u=>u.on!==false).length;
          s+=`<span class="lbl">Versiones nuevas</span><div class="ulist">${N.lista.map((u,k)=>`<label class="ur"><input type="checkbox" data-u="${k}" ${u.on!==false?'checked':''}>${u.icono?`<img src="${esc(u.icono)}" alt="" loading="lazy">`:'<span></span>'}<span><b>${esc(u.nombre||u.archivo)}</b> <small>${esc(u.de)} → ${esc(u.a)}</small>${u.cambio?`<em>${esc(u.cambio)}</em>`:''}</span></label>`).join('')}</div>
            <div class="row" style="margin-top:10px"><button class="btn lamp" id="doup" ${sel&&!ocupado?'':'disabled'}>Actualizar ${sel}</button></div>`}
        s+=`<div id="upst"></div><div class="set"><b>Actualizar solo al abrir Treehouse</b><button class="lever ${prefDe(c,'autoUp',false)?'on':''}" data-p="autoUp" aria-label="Actualizar solo al abrir Treehouse"></button><p>Antes guardo cómo estaba, así si algo se rompe volvés desde acá.</p></div>
          <span class="lbl">Agregar un mod</span><div id="moddz"></div>`}
      const H=X.hist;s+=`<span class="lbl">Cómo estaba antes</span>`;
      if(!H)s+=`<p class="tiny">Leyendo…</p>`;
      else if(!H.length)s+=`<p class="tiny">Todavía no cambió nada. La primera foto la saco antes de la próxima vez que subís a jugar.</p>`;
      else s+=`<div class="hist">${H.map((e,k)=>`<div class="he ${e.ahora?'now':''}"><i></i><span><b>${cuando(e.ts)} · ${hora(e.ts)} · ${e.mods} mods</b>${esc(e.texto)}</span>${e.ahora?'<small>así está ahora</small>':servidor?'':`<button class="x" data-rb="${k}">Volver acá</button>`}</div>`).join('')}</div><div id="rbcf"></div>`;
      const M=X.mods&&X.mods.mods;
      if(M)s+=`<details class="th-det"><summary>Los ${M.length} mods de la casa</summary><div class="mlist">${M.map(m=>`<div class="${m.on?'':'off'}"><span>${esc(m.nombre)}${m.on?'':' (apagado)'}</span><small>${esc(m.version||'')}</small></div>`).join('')}</div></details>`;
      s+=`<div class="foot"><button class="x" id="back">Volver</button></div>`}

    if(tab==='look'){const T=X.tex;
      s+=`<p class="lead">Lo que elijas acá vale solo para ${esc(h.name)}. Las otras casas no se enteran.</p>`;
      if(!T)s+=`<p class="tiny">Mirando la carpeta de la casa…</p>`;
      else if(T.error)s+=`<p class="note">${esc(T.error)}</p>`;
      else{
        s+=`<span class="lbl">Texturas · la de arriba gana</span>`;
        s+=T.packs.length?`<div class="rps">${T.packs.map((p,k)=>`<div class="rp ${p.on?'':'off'}"><i>${k+1}</i>${p.icono?`<img src="${esc(p.icono)}" alt="">`:'<canvas data-sw="#7d8a5a" width="8" height="8"></canvas>'}<span><b>${esc(p.nombre)}</b><small>${esc(p.desc||'')}</small></span><button class="x" data-up="${k}" ${k?'':'disabled'} aria-label="Subir">↑</button><button class="x" data-dn="${k}" ${k<T.packs.length-1?'':'disabled'} aria-label="Bajar">↓</button><button class="lever ${p.on?'on':''}" data-rp="${k}" aria-label="Usar ${esc(p.nombre)}"></button></div>`).join('')}</div><p class="note">Si dos cambian lo mismo, se ve el de más arriba.${T.opciones?'':' Abrí el juego una vez y después las ordenás acá.'}</p>`
          :`<p class="tiny">Esta casa no tiene texturas extra.</p>`;
        s+=`<div class="row" style="margin-top:8px"><button class="btn dim" id="rpmr">Buscar en Modrinth</button></div><div id="rpbus"></div><div id="rpdz"></div>`;
        const g=(cfg&&cfg.graficos)||{},cc={fps:'Sin límite',dist:12,dh:!!g.dh};
        const actual=T.shadersPrendidos?(T.elegido||T.shaderActual):'';
        const lista=[{a:'',n:'Sin shaders',d:'Lo más liviano. Minecraft como siempre.',f:[150,150,150]}].concat(T.shaders.map(a=>({a,n:shLindo(a),d:'',f:fpsDe(a)})));
        s+=`<div class="shhead"><span class="lbl">Shaders</span></div>`;
        if(!T.iris)s+=`<p class="note">${servidor?'El pack del dueño no trae Iris, así que los shaders no se ven. Pedile que lo sume.':'Para ver shaders la casa necesita Iris.'}${!servidor?' <button class="lnkb" id="iris">Agregar Iris</button>':''}</p>`;
        s+=`<div class="shs">${lista.map(sh=>{const f=fpsEst(sh,1,cc);return `<button class="sh ${actual===sh.a?'sel':''}" data-sh="${esc(sh.a)}"><span><b>${esc(sh.n)}</b>${sh.d?`<small>${esc(sh.d)}</small>`:''}</span><span class="fps">${meter(f)}<em>~${f} FPS</em></span></button>`}).join('')}</div>
          <p class="note">Estimado para ${esc(DEV.gpu)} con 12 chunks${cc.dh?' y Distant Horizons':''}, perfil medio. El perfil (bajo, medio, alto) se elige adentro del juego, en Opciones de shaders.</p>
          <div class="row" style="margin-top:8px"><button class="btn dim" id="shmr">Buscar shaders en Modrinth</button></div><div id="shbus"></div><div id="shdz"></div>`}
      s+=`<div class="foot"><button class="x" id="back">Volver</button></div>`}

    if(tab==='bak'){const B=X.copias;
      s+=`<p class="lead">Cada vez que cerrás el juego guardo una copia del mundo. Si se rompe algo, o un creeper explotó donde no debía, volvés a una copia.</p>`;
      if(!B)s+=`<p class="tiny">Leyendo…</p>`;
      else{s+=`<div class="set"><b>Copia al cerrar el juego</b><button class="lever ${B.auto?'on':''}" data-p="copiaAuto" aria-label="Copia al cerrar el juego"></button></div>
        <div class="set"><b>Cuántas guardo</b><span class="seg">${[5,10,20].map(v=>`<button class="${B.guardar===v?'on':''}" data-nk="${v}">${v}</button>`).join('')}</span><p>Además me quedo con una por semana, hasta 8. Ahora ocupan ${mb(B.total||0)}.</p></div>
        <div class="row" style="margin:12px 0 4px"><button class="btn lamp" id="baknow" ${B.mundo&&!ocupado?'':'disabled'}>${ocupado?'Copiando el mundo…':'Hacer una copia ahora'}</button></div>
        ${B.mundo?'':'<p class="note">Todavía no hay mundo: se crea la primera vez que entrás.</p>'}
        <div class="baks">${B.copias.map((b,k)=>`<div class="bk"><span><b>${cuando(b.fecha)} · ${hora(b.fecha)}</b><small>${esc(b.motivo)} · ${mb(b.tam||0)}</small></span><button class="x" data-rs="${k}">Volver a esta</button></div>`).join('')}</div><div id="rscf"></div>`}
      s+=`<div class="foot"><button class="btn dim" id="bakfolder">Abrir carpeta</button><button class="x" id="back">Volver</button></div>`}

    if(tab==='mundos'){const W=X.mundos;
      s+=`<p class="lead">"${c.tipo==='mundo'?'Entrar al mundo':'Subir a jugar'}" abre directo el que está marcado.</p>`;
      if(!W)s+=`<p class="tiny">Leyendo…</p>`;
      else if(!W.mundos.length)s+=`<p class="tiny">Todavía no hay mundos en esta casa.</p>`;
      else s+=`<div class="baks">${W.mundos.map((m,k)=>`<div class="bk"><span><b>${esc(m.nombre||m.carpeta)}</b><small>Día ${m.dia||1} · ${jugaste(m.ultima)}${m.duro?' · extremo':''}${m.version?' · '+esc(m.version):''}</small></span>${m.carpeta===W.elegido?'<small class="now">abre este</small>':`<button class="x" data-mw="${k}">Abrir este</button>`}</div>`).join('')}</div>`;
      s+=`<span class="lbl">Traer un mundo</span><div id="mwdz"></div><p class="note">Lo copio a la casa; el original queda donde está.</p><div class="foot"><button class="x" id="back">Volver</button></div>`}

    if(tab==='fotos'){
      if(!fotos.length)s+=`<p class="lead">Las que sacás con F2 adentro del juego aparecen acá solas.</p>`;
      else if(big!=null){const p=fotos[big],cv=X.fotos.portada===p.archivo||(!X.fotos.portada&&big===0);
        s+=`<div class="phbig"><img src="${esc(FS(p.ruta))}" alt=""></div><p class="tiny">${cuando(p.fecha)} · ${hora(p.fecha)}${cv?' · es la portada de la casa':''} · ${big+1} de ${fotos.length}</p>
          <div class="row" style="margin-top:8px"><button class="x" id="phprev" aria-label="Anterior">‹</button><button class="x" id="phnext" aria-label="Siguiente">›</button>${cv?'':'<button class="btn" id="setcover">Poner de portada</button>'}<button class="btn dim" id="phcopy">Copiar</button><button class="x" id="phall">Todas</button></div>`}
      else s+=`<p class="lead">Las que sacás con F2 adentro del juego aparecen acá solas.</p><div class="phgrid">${fotos.slice(0,120).map((p,k)=>`<button data-pk="${k}" class="${X.fotos.portada===p.archivo?'cv':''}"><img src="${esc(FS(p.ruta))}" alt="" loading="lazy"><span>${cuando(p.fecha)}</span></button>`).join('')}</div>`;
      s+=`<div class="foot">${X.fotos&&X.fotos.carpeta?'<button class="btn dim" id="phfolder">Abrir carpeta</button>':''}<button class="x" id="back">Volver</button></div>`}

    if(tab==='chk'){const K=X.chk;
      if(!K)s+=`<div class="steps"><div class="stp now"><i></i>Revisando la casa</div></div>`;
      else if(K.error)s+=`<p class="note">${esc(K.error)}</p>`;
      else{const F=[...(K.filas||[])];
        if(servidor||c.tipo==='ip'){
          if(h.online)F.unshift({estado:'ok',titulo:'Servidor',detalle:h.jug?`Prendido, con ${h.jug}${+h.slots>0?` de ${h.slots}`:''} adentro.`:'Prendido, sin nadie adentro.'});
          else if(h.calor)F.unshift({estado:'aviso',titulo:'Servidor',detalle:'Descansando por calor. Vuelve solo cuando la compu del servidor se enfría.'});
          else if(h.dormido)F.unshift({estado:'aviso',titulo:'Servidor',detalle:'Durmiendo porque no hay nadie. Se prende solo al subir a jugar (tarda unos minutos).'});
          else F.unshift({estado:'mal',titulo:'Servidor',detalle:c.direccion?'No contesta desde acá: puede estar apagada la compu del dueño o cortado internet.':'Todavía no sé la dirección del servidor.'})}
        {const u=REAL.upd;F.push(u&&u.version?{estado:'aviso',titulo:'Treehouse',detalle:`Tenés la ${REAL.ver||'?'}; salió la ${u.version}. Se instala sola la próxima vez que abras Treehouse.`}:{estado:'ok',titulo:'Treehouse',detalle:`Versión ${REAL.ver||'?'}${u&&u.ultima?', la última.':'.'}`})}
        {const L=Array.isArray(X.esp)?X.esp:[],g=L.reduce((a,x)=>a+x.gb,0);if(g>=0.3)F.push({estado:'aviso',titulo:'Espacio',detalle:`Quedaron ${gbTxt(g)} GB de ${L.length>1?L.length+' casas':'una casa'} que borraste.`,arreglo:{accion:'esp',texto:'Ver'}})}
        const n=F.filter(f=>f.estado!=='ok').length,m=F.filter(f=>f.estado==='mal').length;
        s+=`<p class="lead">${!n?'<b>Todo en orden.</b> Si igual algo anda mal, mirá el libro de arreglos.':m?`<b>${m===1?'Hay algo que':`Hay ${m} cosas que`} no anda.</b> Al lado tenés cómo arreglarlo.`:`<b>Anda, pero ${n===1?'hay algo':`hay ${n} cosas`} para mirar.</b>`}</p><div class="chks">${F.map((f,k)=>`<div class="chk ${f.estado}"><i aria-hidden="true"></i><div><b>${esc(f.titulo)}</b><p>${esc(f.detalle)}</p></div>${f.arreglo?`<button class="btn" data-fx="${esc(f.arreglo.accion)}">${esc(f.arreglo.texto)}</button>`:''}</div>`).join('')}</div>`}
      s+=`<div class="foot"><button class="x" id="back">Volver</button><button class="x" id="rechk">Revisar de nuevo</button>${K&&K.filas?'<button class="x" id="cpchk">Copiar para mandar</button>':''}</div>`}

    if(tab==='fixes'){const A=X.arr;
      if(!A)s+=`<p class="tiny">Leyendo…</p>`;
      else{
        if(A.crash)s+=`<div class="crash"><b>Último cierre feo · ${cuando(A.crash.fecha)}, ${hora(A.crash.fecha)}</b><p>${esc(A.crash.descripcion||'Minecraft se cerró solo y dejó un informe.')} Si querés que alguien más lo mire, le pasás el informe con un link.</p><button class="btn" id="shlog" data-cual="crash">Compartir el informe</button><div id="shst"></div></div>`;
        else if(A.log)s+=`<div class="crash"><b>Último registro · ${cuando(A.log.fecha)}, ${hora(A.log.fecha)}</b><p>No hubo cierres feos. Si algo anda raro, el registro del juego sirve para que te ayuden.</p><button class="btn" id="shlog" data-cual="log">Compartir el registro</button><div id="shst"></div></div>`;
        const E=[].concat((A.informes||[]).map(x=>({f:x.fecha,t:x.texto,d:true})),(A.libro||[]).map(x=>({f:x.fecha,t:x.texto}))).sort((a,b)=>b.f-a.f).slice(0,40);
        s+=E.length?E.map(x=>`<div class="fix"><b>${cuando(x.f)}</b>${esc(x.t)}${x.d?'<small>lo que encontró el arreglador</small>':''}</div>`).join(''):`<p class="lead">Todavía no hubo nada que arreglar. Lo que haga el arreglador, o lo que cambies en la casa, queda anotado acá.</p>`}
      s+=`<div class="foot"><button class="x" id="back">Volver</button></div>`}

    if(tab==='cfg'){if(!cfg){s+='<p class="lead">Leyendo los ajustes…</p>'}else{const g=cfg.graficos||{},ram=+cfg.ramGB||0,max=Math.max(4,REAL.ram-2),acc=prefDe(c,'acceso',null);
      s+=`<div class="set"><b>Memoria para el juego</b><span id="ramv">${ram?`${ram} GB de ${REAL.ram}`:servidor?'La que pide el servidor':'La de siempre'}</span><input type="range" min="2" max="${max}" step="1" value="${ram||Math.min(6,max)}" id="ram" aria-label="Memoria para el juego"><p>${ram?`<button class="lnkb" id="ramauto">Volver a ${servidor?'la que pide el servidor':'la de siempre'}</button>`:`Si la tocás, queda fija. En esta compu, más de ${Math.max(3,REAL.ram-4)} GB le saca aire a Windows.`}</p></div>
        <div class="set"><b>Modo liviano</b><button class="lever ${g.rendimiento?'on':''}" data-g="rendimiento" aria-label="Modo liviano"></button><p>Menos chunks y efectos, para compus justas.</p></div>
        <div class="set"><b>Shaders</b><button class="lever ${g.shaders?'on':''}" data-g="shaders" aria-label="Shaders"></button><p>${g.shaderElegido?esc(shLindo(g.shaderElegido)):'Los que traiga la casa'}. <button class="lnkb" id="look2">Elegir cuál</button></p></div>
        <div class="set"><b>Distant Horizons</b><button class="lever ${g.dh?'on':''}" data-g="dh" aria-label="Distant Horizons"></button><p>Ver el paisaje muy lejos, si la casa lo trae.</p></div>
        <p class="note">Se aplica la próxima vez que subís a jugar.</p>`;
      if(servidor||c.tipo==='ip')s+=`<div class="set"><b>Avisarme cuando entra alguien</b><button class="lever ${prefDe(c,'avisar',true)?'on':''}" data-p="avisar" aria-label="Avisarme cuando entra alguien"></button><p>Mientras Treehouse está abierto le pregunto al server quién está, cada 2 minutos. Si estás jugando no aviso.</p></div>`;
      const CU=REAL.cuentas&&REAL.cuentas.cuentas||[];
      if(CU.length&&servidor){const v=prefDe(c,'cuenta','auto');s+=`<div class="set"><b>Entrar con</b><span class="seg">${[['auto','Sola'],['ms','Microsoft'],['nick','Nombre']].map(([k,t])=>`<button class="${v===k?'on':''}" data-cu="${k}">${t}</button>`).join('')}</span><p>Sola: Microsoft si el servidor lo pide, si no tu nombre de siempre.</p></div>`}
      s+=`<div class="set"><b>Acceso directo en el escritorio</b><button class="btn dim" id="lnk" ${ocupado?'disabled':''}>${acc?'Sacarlo':'Crear'}</button><p>Un ícono con la foto de la casa. Lo tocás y entra directo a ${esc(h.name)}, sin pasar por el bosque.</p></div>
        ${acc?`<div class="deskico"><figure><canvas id="icov" width="16" height="16"></canvas><figcaption>${esc(h.name)}</figcaption></figure><code>treehouse://jugar/${esc(c.id)}</code></div>`:''}`;
      if(servidor)s+=`<div class="set"><b>Link del dueño</b><button class="btn dim" id="lnkd">Cambiar</button><p>Si el dueño te pasó uno nuevo.</p></div>
        ${cambiarLink?'<div class="row" style="flex-wrap:nowrap;margin-top:6px"><input class="in" id="nl" placeholder="ftp://…" autocomplete="off" spellcheck="false"><button class="btn" id="nlok">Guardar</button></div>':''}`;
      s+=`<div class="foot"><button class="btn dim red" id="del" style="color:#f0b3a6">Borrar casa</button><button class="x" id="back">Volver</button></div><div id="cf"></div>`}}

    if(tab==='share'){
      if(c.tipo==='ip')s+=`<p class="lead">Le pasás este link a tu amigo. Si tiene Treehouse, lo toca y se le arma la casa de <b>${esc(h.name)}</b>. Si juega con otro launcher, le alcanza con la dirección.</p>
        <div class="invlink"><code id="inv">treehouse://ip/${esc(c.direccion)}</code><button class="btn lamp" id="copy">Copiar</button></div>
        <div class="invlink" style="margin-top:6px"><code id="inv2">${esc(c.direccion)}</code><button class="btn" id="copy2">Copiar</button></div>`;
      else s+=`<p class="lead">Le pasás un link a tu amigo y entra a <b>${esc(h.name)}</b> con los mismos mods, sin instalar nada a mano.</p>
        <div class="invsteps"><div class="st">Copiás el link y se lo pasás por WhatsApp, Discord o lo que sea.</div><div class="st">Si tiene Treehouse, lo toca (o lo pega en Construir casa) y se le arma esta casa.</div><div class="st">Si usa el launcher viejo, le pasás el de abajo.</div></div>
        <div class="invlink"><code id="inv">…</code><button class="btn lamp" id="copy">Copiar</button></div>
        <div class="invlink" style="margin-top:6px"><code id="inv2">…</code><button class="btn" id="copy2">Copiar</button></div>
        <p class="note">Ojo: los dos links traen la clave del FTP del dueño. Pasáselos solo a gente de confianza.</p>`;
      s+=`<div class="foot"><button class="x" id="back">Volver</button></div>`}

    el.innerHTML=s;el.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>closePanel());
    const on=(q,fn)=>{const b=el.querySelector(q);if(b)b.onclick=fn};
    const go=(t,carga)=>()=>{tab=t;big=null;if(carga)carga();render();el.scrollTop=0};
    el.querySelectorAll('canvas[data-cara]').forEach(pintarCara);
    el.querySelectorAll('canvas[data-sw]').forEach(cv=>{const g=cv.getContext('2d'),r=mulberry(31);for(let y=0;y<8;y++)for(let x=0;x<8;x++){g.fillStyle=mix(cv.dataset.sw,r()<.5?'#000000':'#ffffff',r()*.28);g.fillRect(x,y,1,1)}});
    on('#wake',async e=>{e.currentTarget.disabled=true;if(await despertarCasa(h))render();else{toast('No pude despertarlo: puede que ya esté prendiendo o que no conteste desde acá.');render()}});
    on('#play',()=>correr(h,'jugar'));on('#ver',()=>abrirObra(h));on('#back',go('main'));
    on('#upd',go('upd',()=>{cargar('hist','casa_historial');cargar('mods','casa_mods');if(servidor)cargar('camb','casa_cambios')}));on('#upd2',el.querySelector('#upd')?el.querySelector('#upd').onclick:null);
    on('#look',go('look',()=>{X.tex=null;cargar('tex','casa_texturas');if(!cfg)TH.invoke('casa_config',{id:c.id}).then(v=>{cfg=v;if(tab==='look')render()})}));
    on('#bak',go('bak',()=>cargar('copias','casa_copias')));on('#mundos',go('mundos',()=>cargar('mundos','casa_mundos')));
    on('#fotos',go('fotos',()=>cargar('fotos','casa_fotos')));on('#fotos2',()=>{tab='fotos';const f=X.fotos.fotos;big=Math.max(0,f.findIndex(x=>x.archivo===X.fotos.portada));render()});
    on('#fixes',go('fixes',()=>cargar('arr','casa_arreglos')));
    on('#chk',go('chk',()=>{X.chk=null;cargar('chk','casa_chequeo');cargar('esp','casas_huerfanas')}));on('#rechk',()=>{X.chk=null;render();cargar('chk','casa_chequeo');cargar('esp','casas_huerfanas')});
    on('#cpchk',async()=>{const v=await TH.invoke('ajustes').then(a=>a.version).catch(()=>'?');const ic={ok:'✅',aviso:'⚠️',mal:'❌'};
      const filas=[...el.querySelectorAll('.chk')].map(d=>`${ic[[...d.classList].find(k=>ic[k])]||'•'} ${d.querySelector('b').textContent}: ${d.querySelector('p').textContent}`);
      copiar(`Revisión de ${h.name} (${document.title||'Tellurion'} ${v}, ${new Date().toLocaleString('es-AR',{hour12:false})}):`+String.fromCharCode(10)+filas.join(String.fromCharCode(10)),'Copiado: pegalo en WhatsApp o donde quieras.')});
    el.querySelectorAll('[data-fx]').forEach(b=>b.onclick=()=>{const a=b.dataset.fx;
      if(a==='jugar'){tab='main';render();correr(h,'jugar')}
      else if(a==='crash')TH.invoke('abrir_carpeta',{ruta:X.chk.crashes||c.carpetaJuego});
      else if(a==='esp')panelEspacio(Array.isArray(X.esp)?X.esp.slice():[]);
      else if(a==='rend'){b.disabled=true;TH.invoke('casa_ajustes',{id:c.id,cambios:{graficos:{rendimiento:true}}}).then(()=>{toast('Listo: modo rendimiento prendido. Se aplica la próxima vez que subas a jugar.');X.chk=null;render();cargar('chk','casa_chequeo')},e=>{b.disabled=false;toast(String(e))})}
      else if(a==='cfg')go('cfg',()=>{cfg=null;TH.invoke('casa_config',{id:c.id}).then(v=>{cfg=v;if(vivo()&&tab==='cfg')render()})})()});
    on('#cfg',go('cfg',()=>{cfg=null;TH.invoke('casa_config',{id:c.id}).then(v=>{cfg=v;if(vivo()&&tab==='cfg')render()})}));
    on('#share',go('share',async()=>{if(c.tipo==='ip')return;try{const l=await TH.invoke('casa_enlace',{id:c.id});const a=el.querySelector('#inv'),b=el.querySelector('#inv2');if(a)a.textContent='treehouse://unirse/'+b64url(l);if(b)b.textContent=l}catch(e){toast(String(e))}}));
    on('#folder',()=>TH.invoke('abrir_carpeta',{ruta:c.carpetaJuego}));
    on('#copy',()=>copiar(el.querySelector('#inv').textContent,'Link copiado. Pegáselo a tu amigo.'));on('#copy2',()=>copiar(el.querySelector('#inv2').textContent,'Copiado.'));
    el.querySelectorAll('.lever').forEach(lever);
    el.querySelectorAll('.lever[data-p]').forEach(b=>b.addEventListener('click',()=>{const k=b.dataset.p,v=b.classList.contains('on');ponerPref(c,k,v);if(k==='copiaAuto'&&X.copias)X.copias.auto=v}));

    // mods y versiones
    el.querySelectorAll('[data-u]').forEach(cb=>cb.onchange=()=>{X.nov.lista[+cb.dataset.u].on=cb.checked;const n=X.nov.lista.filter(u=>u.on!==false).length,b=el.querySelector('#doup');b.textContent=`Actualizar ${n}`;b.disabled=!n});
    on('#doup',async()=>{const sel=X.nov.lista.filter(u=>u.on!==false);if(!sel.length||ocupado)return;ocupado=true;el.querySelector('#doup').disabled=true;
      el.querySelector('#upst').innerHTML=`<div class="steps"><div class="stp ok"><i></i>Guardando cómo estaba la casa</div><div class="stp now"><i></i>Bajando ${sel.length>1?sel.length+' mods':esc(sel[0].nombre||sel[0].archivo)}</div></div>`;
      try{await TH.invoke('casa_actualizar',{id:c.id,cuales:sel});X.nov.lista=X.nov.lista.filter(u=>u.on===false);toast(`Listo, ${sel.length>1?`${sel.length} mods actualizados`:'mod actualizado'}. Si algo anda raro, volvés atrás desde acá.`,4800)}
      catch(e){toast('No pude terminar: '+e,6000)}
      ocupado=false;cargar('hist','casa_historial');cargar('mods','casa_mods')});
    el.querySelectorAll('[data-rb]').forEach(b=>b.onclick=()=>{const e=X.hist[+b.dataset.rb];
      pregunta('#rbcf',`¿Volvemos a como estaba el ${cuando(e.ts)}?`,`Los mods quedan como ese día. Lo de ahora queda guardado, por si te arrepentís.${conMundo(c)?' El mundo no se toca.':''}`,'Sí, volver',async()=>{
        if(r0()&&r0().activo){toast('La casa está abierta: cerrá el juego primero.');return}
        try{await TH.invoke('casa_volver',{id:c.id,ts:e.ts});toast(`Listo, la casa quedó como el ${cuando(e.ts)}.`)}catch(x){toast(String(x),6000)}
        cargar('hist','casa_historial');cargar('mods','casa_mods');X.novT=0})});
    if(tab==='upd'&&local)zonaSoltar(el,'#moddz','Soltá acá el .jar del mod','Mods de Minecraft|*.jar',async p=>{let n=0;for(const x of p){try{await TH.invoke('casa_agregar_archivo',{id:c.id,adonde:'mods',ruta:x});n++}catch(e){toast(String(e))}}
      if(n){TH.invoke('casa_anotar',{id:c.id,texto:`Agregué ${n>1?n+' mods':'un mod'} a mano`});toast(n>1?`Agregué ${n} mods.`:'Mod agregado.');cargar('mods','casa_mods')}});

    // texturas y shaders
    const T=X.tex;
    const guardarPacks=()=>TH.invoke('casa_texturas_guardar',{id:c.id,activos:T.packs.filter(p=>p.on).map(p=>p.archivo)}).catch(e=>toast(String(e),5200));
    el.querySelectorAll('[data-up],[data-dn]').forEach(b=>b.onclick=()=>{const k=+(b.dataset.up||b.dataset.dn),j=b.dataset.up?k-1:k+1;[T.packs[k],T.packs[j]]=[T.packs[j],T.packs[k]];guardarPacks();render()});
    el.querySelectorAll('.lever[data-rp]').forEach(b=>b.addEventListener('click',()=>{const p=T.packs[+b.dataset.rp];p.on=b.classList.contains('on');b.closest('.rp').classList.toggle('off',!p.on);guardarPacks()}));
    el.querySelectorAll('[data-sh]').forEach(b=>b.onclick=async()=>{const a=b.dataset.sh||null;
      try{await TH.invoke('casa_shader',{id:c.id,archivo:a});T.shadersPrendidos=!!a;if(a)T.elegido=a;if(cfg){cfg.graficos=Object.assign({},cfg.graficos,{shaders:!!a},a?{shaderElegido:a}:{})}render();toast(a?`${shLindo(a)} para la próxima vez que entrás.`:'Shaders apagados.')}catch(e){toast(String(e))}});
    if(tab==='look'&&T&&!T.error){
      zonaSoltar(el,'#rpdz','Soltá acá el .zip de un resource pack o de un shader','Packs|*.zip',async p=>{for(const x of p){const sh=/shader/i.test(x);try{const n=await TH.invoke('casa_agregar_archivo',{id:c.id,adonde:sh?'shaderpacks':'resourcepacks',ruta:x});toast(`${shLindo(n)} agregado.`)}catch(e){toast(String(e))}}X.tex=null;cargar('tex','casa_texturas')});
      on('#rpmr',()=>buscarMR('#rpbus','resourcepack'));on('#shmr',()=>buscarMR('#shbus','shader'));
      on('#iris',async()=>{const b=el.querySelector('#iris');b.disabled=true;b.textContent='Buscando Iris…';
        try{const cg=cargadorDe(c),R=await TH.invoke('pack_resolver',{mods:[cg==='forge'?'oculus':'iris'],cargador:cg,minecraft:c.minecraft});
          if(!R.archivos.length)throw `Iris no tiene versión para ${verTxt({minecraft:c.minecraft,cargador:c.cargador,instalada:true})}.`;
          for(const f of R.archivos)await TH.invoke('casa_bajar',{id:c.id,adonde:'mods',url:f.url,archivo:f.archivo,sha1:f.sha1});
          toast(`Listo: ${R.archivos.map(f=>f.nombre).join(' y ')}.`);X.tex=null;cargar('tex','casa_texturas')}catch(e){toast(String(e),6000);b.disabled=false;b.textContent='Agregar Iris'}})}
    // buscar resource packs o shaders en Modrinth para esta versión
    async function buscarMR(sel,tipo){const box=el.querySelector(sel);if(!box)return;
      box.innerHTML=`<div class="row" style="flex-wrap:nowrap;margin-top:8px"><input class="in" id="q-${tipo}" placeholder="${tipo==='shader'?'Complementary, BSL…':'Faithful, Fresh Animations…'}" autocomplete="off"></div><div class="mrs"><p class="tiny">Buscando…</p></div>`;
      const inp=box.querySelector('input'),res=box.querySelector('.mrs');let tm=0,vuelta=0;
      const buscar=async()=>{const k=++vuelta;const f=JSON.stringify([[`project_type:${tipo}`],[`versions:${c.minecraft}`]]);
        let v;try{v=await MR(`/search?query=${encodeURIComponent(inp.value.trim())}&limit=8&index=${inp.value.trim()?'relevance':'downloads'}&facets=${encodeURIComponent(f)}`)}catch(e){res.innerHTML=`<p class="note">${esc(e)}</p>`;return}
        if(k!==vuelta||!box.isConnected)return;
        res.innerHTML=v.hits.length?v.hits.map((p,j)=>`<div class="mr">${p.icon_url?`<img src="${esc(p.icon_url)}" alt="" loading="lazy">`:'<span></span>'}<span><b>${esc(p.title)}</b><small>${esc(p.description)}${tipo==='shader'?` · ~${fpsEst({f:fpsDe(p.title)},1,{fps:'Sin límite',dist:12,dh:false})} FPS`:''}</small></span><button class="btn dim" data-mr="${j}">Bajar</button></div>`).join(''):`<p class="tiny">No encontré nada para ${esc(c.minecraft)}.</p>`;
        res.querySelectorAll('[data-mr]').forEach(b=>b.onclick=async()=>{const p=v.hits[+b.dataset.mr];b.disabled=true;b.textContent='Bajando…';
          try{const vs=await MR(`/project/${p.project_id}/version?game_versions=${encodeURIComponent(JSON.stringify([c.minecraft]))}`+(tipo==='shader'?`&loaders=${encodeURIComponent('["iris"]')}`:''));
            const ver=vs[0];if(!ver)throw 'No tiene versión para '+c.minecraft;const fl=ver.files.find(f=>f.primary)||ver.files[0];
            const n=await TH.invoke('casa_bajar',{id:c.id,adonde:tipo==='shader'?'shaderpacks':'resourcepacks',url:fl.url,archivo:fl.filename,sha1:fl.hashes.sha1});
            if(tipo==='shader'){await TH.invoke('casa_shader',{id:c.id,archivo:n});toast(`${p.title} listo y elegido.`)}
            else{const T2=await TH.invoke('casa_texturas',{id:c.id});const act=[n].concat(T2.packs.filter(x=>x.on&&x.archivo!==n).map(x=>x.archivo));await TH.invoke('casa_texturas_guardar',{id:c.id,activos:act}).catch(()=>{});toast(`${p.title} quedó arriba de todo.`)}
            X.tex=null;cargar('tex','casa_texturas')}catch(e){toast(String(e),5200);b.disabled=false;b.textContent='Bajar'}})};
      inp.oninput=()=>{clearTimeout(tm);tm=setTimeout(buscar,350)};buscar();if(!COARSE)inp.focus()}

    // copias del mundo
    el.querySelectorAll('[data-nk]').forEach(b=>b.onclick=()=>{const v=+b.dataset.nk;X.copias.guardar=v;ponerPref(c,'copiasGuardar',v);el.querySelectorAll('[data-nk]').forEach(o=>o.classList.toggle('on',o===b))});
    on('#baknow',async()=>{if(ocupado)return;ocupado=true;render();try{await TH.invoke('casa_copiar',{id:c.id,motivo:'a mano'});toast('Copia guardada.')}catch(e){toast(String(e),5200)}ocupado=false;cargar('copias','casa_copias')});
    el.querySelectorAll('[data-rs]').forEach(b=>b.onclick=()=>{const e=X.copias.copias[+b.dataset.rs];
      pregunta('#rscf',`¿Volvemos el mundo al ${cuando(e.fecha)} a las ${hora(e.fecha)}?`,'Antes guardo una copia de cómo está ahora, por si te arrepentís.','Sí, volver',async()=>{
        if(r0()&&r0().jugando){toast('El juego está abierto: cerralo primero.');return}
        try{await TH.invoke('casa_volver_copia',{id:c.id,archivo:e.archivo});toast(`Listo. El mundo quedó como el ${cuando(e.fecha)}.`)}catch(x){toast(String(x),6000)}
        cargar('copias','casa_copias');cargar('mundo','casa_mundo_info')})});
    on('#bakfolder',()=>X.copias&&TH.invoke('abrir_carpeta',{ruta:X.copias.carpeta}));

    // mundos
    el.querySelectorAll('[data-mw]').forEach(b=>b.onclick=async()=>{const m=X.mundos.mundos[+b.dataset.mw];try{await TH.invoke('casa_mundo_elegir',{id:c.id,carpeta:m.carpeta});X.mundos.elegido=m.carpeta;cargar('mundo','casa_mundo_info');render()}catch(e){toast(String(e))}});
    if(tab==='mundos')zonaSoltar(el,'#mwdz','Soltá acá la carpeta o el .zip del mundo','Mundos|*.zip;level.dat',async p=>{for(const x of p){toast('Copiando el mundo…');try{const r=await TH.invoke('mundo_traer',{ruta:x,id:c.id});toast(`Listo, ${r.info&&r.info.nombre||r.carpeta} está en la casa.`)}catch(e){toast(String(e),6000)}}cargar('mundos','casa_mundos');cargar('mundo','casa_mundo_info')},true);

    // fotos
    el.querySelectorAll('[data-pk]').forEach(b=>b.onclick=()=>{big=+b.dataset.pk;render()});
    on('#phall',()=>{big=null;render()});
    on('#phprev',()=>{big=(big+fotos.length-1)%fotos.length;render()});on('#phnext',()=>{big=(big+1)%fotos.length;render()});
    on('#setcover',()=>{const a=fotos[big].archivo;X.fotos.portada=a;c.portada=a;TH.invoke('casa_portada',{id:c.id,archivo:a});toast('Ahora es la portada de la casa.');render()});
    on('#phcopy',()=>TH.invoke('foto_copiar',{id:c.id,archivo:fotos[big].archivo}).then(()=>toast('Foto copiada. Pegala donde quieras.'),e=>toast(String(e))));
    on('#phfolder',()=>TH.invoke('abrir_carpeta',{ruta:X.fotos.carpeta}));

    // libro de arreglos: compartir el log tapando lo personal
    on('#shlog',()=>{const btn=el.querySelector('#shlog'),cual=btn.dataset.cual,b=el.querySelector('#shst');btn.hidden=true;
      b.innerHTML=`<div class="confirm"><b>Antes de subirlo, tapo esto</b><div class="redact"><div><s>tu usuario de Windows</s> → <code>&lt;usuario&gt;</code></div><div><s>las IP</s> → <code>&lt;ip&gt;</code></div><div><s>los links ftp:// con clave</s> → se borran</div><div><s>el token de tu sesión</s> → se borra</div><div>tu nombre de Minecraft queda: sirve para que te ayuden</div></div>
        <p class="lead" style="margin:6px 0 10px">Lo subo a mclo.gs, que lo muestra ordenado y marca los errores. Se borra solo si nadie lo abre en 90 días.</p><div class="row"><button class="btn lamp" id="lgup">Subir y copiar el link</button><button class="x" id="lgno">No</button></div></div>`;
      on('#lgno',()=>{b.innerHTML='';btn.hidden=false});
      on('#lgup',async()=>{b.innerHTML=`<div class="steps"><div class="stp ok"><i></i>Tapando lo personal</div><div class="stp now"><i></i>Subiendo a mclo.gs</div></div>`;
        let link;try{link=await TH.invoke('casa_subir_log',{id:c.id,cual})}catch(e){b.innerHTML=`<p class="note">${esc(e)}</p>`;btn.hidden=false;return}
        if(!b.isConnected)return;b.innerHTML=`<div class="invlink" style="margin-top:10px"><code>${esc(link)}</code><button class="btn lamp" id="lgcp">Copiar</button></div><p class="note">Pegalo donde estés pidiendo ayuda. El que lo abre no ve tu usuario de Windows ni tu IP.</p>`;
        copiar(link,'Link del log copiado.');on('#lgcp',()=>copiar(link,'Link del log copiado.'))})});

    // ajustes
    const guardar=cambios=>TH.invoke('casa_ajustes',{id:c.id,cambios}).catch(e=>toast(String(e)));
    el.querySelectorAll('.lever[data-g]').forEach(b=>b.addEventListener('click',()=>{const k=b.dataset.g,v=b.classList.contains('on');cfg.graficos=Object.assign({},cfg.graficos,{[k]:v});guardar({graficos:{[k]:v}})}));
    const ram=el.querySelector('#ram');if(ram){ram.oninput=()=>{el.querySelector('#ramv').textContent=`${ram.value} GB de ${REAL.ram}`};ram.onchange=()=>{cfg.ramGB=+ram.value;guardar({ramGB:+ram.value});render()}}
    on('#ramauto',()=>{cfg.ramGB=0;guardar({ramGB:0});render()});
    on('#look2',go('look',()=>{X.tex=null;cargar('tex','casa_texturas')}));
    el.querySelectorAll('[data-cu]').forEach(b=>b.onclick=()=>{ponerPref(c,'cuenta',b.dataset.cu);el.querySelectorAll('[data-cu]').forEach(o=>o.classList.toggle('on',o===b))});
    on('#lnkd',()=>{cambiarLink=!cambiarLink;render()});
    on('#nlok',()=>{const v=el.querySelector('#nl').value.trim();if(!/^ftp:\/\/\S+/i.test(v)){toast('Tiene que empezar con ftp://');return}guardar({enlace:v});cambiarLink=false;toast('Listo, la próxima vez entra con el link nuevo.');render()});
    const icov=el.querySelector('#icov');if(icov)iconoCasa(h,16).then(u=>{const i=new Image();i.onload=()=>icov.getContext('2d').drawImage(i,0,0,16,16);i.src=u});
    on('#lnk',async()=>{if(ocupado)return;ocupado=true;const crear=!prefDe(c,'acceso',null);render();
      try{const r=await TH.invoke('casa_acceso',{id:c.id,nombre:h.name,icono:crear?await iconoCasa(h,64):null,crear});c.prefs=c.prefs||{};if(crear)c.prefs.acceso=r;else delete c.prefs.acceso;
        toast(crear?`Listo, ${h.name} quedó en el escritorio.`:'Lo saqué del escritorio.')}catch(e){toast(String(e),5200)}ocupado=false;render()});
    on('#del',()=>{el.querySelector('#cf').innerHTML=`<div class="confirm"><b>¿La sacamos del bosque?</b><p class="lead" style="margin:6px 0 10px">La casa se va de Treehouse. La carpeta del juego, con tus mundos${servidor?' y mods':', mods y copias'}, queda en tu compu.</p><div class="row"><button class="btn" id="yes">Sí, sacarla</button><button class="x" id="no">No</button></div></div>`;
      on('#yes',async()=>{if(r0()&&r0().activo){toast('Está trabajando: cortalo primero.');return}if(prefDe(c,'acceso',null))await TH.invoke('casa_acceso',{id:c.id,nombre:h.name,icono:null,crear:false}).catch(()=>{});
        try{await TH.invoke('casa_borrar',{id:c.id})}catch(e){toast(String(e));return}closePanel();h.casa=null;h.th=null;h.abandon();if(typeof sobrantes==='function')setTimeout(sobrantes,2600)});
      on('#no',()=>{el.querySelector('#cf').innerHTML=''})})};
  function pregunta(box,titulo,txt,si,fn){const cf=el.querySelector(box);if(!cf)return;cf.innerHTML=`<div class="confirm"><b>${esc(titulo)}</b><p class="lead" style="margin:6px 0 10px">${txt}</p><div class="row"><button class="btn" id="cfy">${si}</button><button class="x" id="cfn">No</button></div></div>`;
    cf.querySelector('#cfy').onclick=()=>{cf.innerHTML='';fn()};cf.querySelector('#cfn').onclick=()=>{cf.innerHTML=''};cf.scrollIntoView({block:'nearest',behavior:RM?'auto':'smooth'})}
  h.repintar=render;render()};

// el ícono del acceso directo: la portada (o la última foto) recortada, con la marca del mundo
async function iconoCasa(h,px){const c=cnv(px),g=c.getContext('2d');g.imageSmoothingEnabled=px>16;
  const f=h.th&&h.th.fotos&&h.th.fotos.fotos||[],p=f.find(x=>x.archivo===h.casa.portada)||f[0];
  let ok=false;if(p){try{const u=await TH.invoke('archivo_data',{ruta:p.ruta});const i=new Image();await new Promise((res,rej)=>{i.onload=res;i.onerror=rej;i.src=u});
    const lado=Math.min(i.width,i.height);g.drawImage(i,(i.width-lado)/2,(i.height-lado)/2,lado,lado,0,0,px,px);ok=true}catch(e){}}
  if(!ok){g.fillStyle='#5b8a3a';g.fillRect(0,0,px,px);g.fillStyle='#a77b4b';g.fillRect(px*.2,px*.45,px*.6,px*.45);g.fillStyle='#6b4a2c';g.fillRect(px*.12,px*.35,px*.76,px*.12);g.fillStyle='#ffd56b';g.fillRect(px*.44,px*.62,px*.14,px*.14)}
  g.imageSmoothingEnabled=false;const m=Math.round(px*.42);g.drawImage(glyph(h.casa.tipo==='mundo'?'world':'link'),px-m-1,px-m-1,m,m);
  return c.toDataURL('image/png')}

/* aviso cuando entra un amigo: el cartel que cuelga arriba */
REAL.avisos=true;
friendJoin=function(h,quien){if(!h||!h.casa||!REAL.avisos||prefDe(h.casa,'avisar',true)===false)return false;
  if(Object.values(RUN).some(r=>r.jugando))return false;
  document.querySelectorAll('.fj').forEach(o=>o.remove());
  const el=document.createElement('div');el.className='fj';el.setAttribute('role','status');
  el.innerHTML=`<div class="sw"><div class="ropes"></div><div class="sign"><div class="row" style="align-items:center;gap:10px;flex-wrap:nowrap"><canvas data-cara="${esc(quien)}" width="8" height="8" style="width:32px;height:32px;image-rendering:pixelated;border:2px solid var(--wood-edge)"></canvas><b>${esc(quien)} entró a ${esc(h.name)}</b></div><small>Ahora son ${h.jug||1} de ${h.slots||'?'}</small><div class="row"><button class="btn lamp" data-a="in">Entrar</button><button class="x" data-a="no">Ahora no</button></div><button class="mute" data-a="mute">No avisarme de esta casa</button></div></div>`;
  document.body.appendChild(el);el.querySelectorAll('canvas[data-cara]').forEach(pintarCara);el.addEventListener('pointerdown',e=>e.stopPropagation());
  if(!FOCO)TH.invoke('ventana',{accion:'atencion'}).catch(()=>{});
  const chau=()=>{if(!el.isConnected)return;el.classList.add('fall');setTimeout(()=>el.remove(),1200)};const t=setTimeout(chau,14000);
  el.querySelectorAll('[data-a]').forEach(b=>b.onclick=()=>{clearTimeout(t);const a=b.dataset.a;chau();
    if(a==='in'){focusTree(h.i);correr(h,'jugar')}
    if(a==='mute'){ponerPref(h.casa,'avisar',false);toast(`De ${h.name} no te aviso más. Se vuelve a prender en Ajustes de la casa.`,4800)}});
  return true};

// autoactualizar las casas que lo pidieron (una vez por arranque, en el fondo)
async function autoActualizar(){for(const h of houses){const c=h.casa;if(!c||!c.tipo||c.tipo==='ip'||!prefDe(c,'autoUp',false))continue;
  let N;try{N=await TH.invoke('casa_novedades',{id:c.id})}catch(e){continue}
  if(!N.lista||!N.lista.length)continue;if(RUN[c.id]&&RUN[c.id].activo)continue;
  try{await TH.invoke('casa_actualizar',{id:c.id,cuales:N.lista});toast(`${h.name}: actualicé ${N.lista.length>1?N.lista.length+' mods':N.lista[0].nombre||'un mod'}. Si algo anda raro, volvés atrás en Mods y versiones.`,6500)}
  catch(e){toast(`${h.name}: no pude actualizar los mods solo (${e}). La casa quedó como estaba; probá desde Mods y versiones.`,8000)}}}
// Enter en la pantalla de una casa = "Subir a jugar" (si no estás escribiendo ni parado en otro botón)
document.addEventListener('keydown',e=>{if(e.key!=='Enter'||e.repeat||!panel||!panel.isConnected)return;
  if(e.target&&e.target.closest&&e.target.closest('input,textarea,select,button,[contenteditable]'))return;
  const b=panel.querySelector('#play');if(b&&!b.disabled){e.preventDefault();b.click()}});
