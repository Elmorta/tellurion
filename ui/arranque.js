// Antes de armar el bosque hacen falta las texturas de Minecraft: Treehouse las saca del jar del
// juego (ver src-tauri/src/texturas.rs). Recién con eso corre el código del bosque (#bosque).
(async()=>{
  const tapa=document.createElement('div');
  tapa.style.cssText='position:fixed;inset:0;z-index:99;display:grid;place-items:center;background:#1a120b;color:#f4e8cd;font:18px "Atkinson Hyperlegible","Segoe UI",sans-serif;text-align:center;padding:16px';
  tapa.innerHTML='<div><div style="font:34px \'Patrick Hand\',cursive;margin-bottom:8px">'+(document.title==='Tellurion'?'Preparando el taller':'Preparando el bosque')+'</div><div id="tapaTxt" style="color:#d8c49c">Buscando las texturas de Minecraft en tu compu…</div></div>';
  document.body.appendChild(tapa);
  const aviso=setTimeout(()=>{const t=document.getElementById('tapaTxt');if(t)t.textContent='No encontré Minecraft 1.21.1 en tu compu: lo bajo de Mojang (una sola vez, unos 25 MB)…'},2500);
  try{
    const mapa=await (await fetch('texturas.json')).json();
    const tex=await window.__TAURI__.core.invoke('texturas',{mapa});
    clearTimeout(aviso);
    Object.assign(MCT,tex);
    const s=document.createElement('script');s.textContent=document.getElementById('bosque').textContent;document.body.appendChild(s);
    tapa.style.transition='opacity .5s';tapa.style.opacity='0';setTimeout(()=>tapa.remove(),600);
  }catch(e){
    clearTimeout(aviso);
    tapa.querySelector('#tapaTxt').textContent=String(e);
    const b=document.createElement('button');b.textContent='Probar de nuevo';b.style.cssText='margin-top:14px;font:inherit;font-weight:700;padding:9px 14px;background:#efbd52;border:3px solid #2c1b0f;cursor:pointer';
    b.onclick=()=>location.reload();tapa.firstChild.appendChild(b);
  }
})();
