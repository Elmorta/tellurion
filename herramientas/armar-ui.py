# Arma ui/index.html a partir del prototipo:
#  - sin texturas de Minecraft adentro (las lee el launcher del jar de cada uno, ver ui/texturas.json)
#  - three.js y las fuentes desde la carpeta de la app (anda sin internet)
#  - el código del prototipo corre recién cuando llegan las texturas (ui/arranque.js), y después la parte real (ui/real.js)
# Uso: python -I herramientas/armar-ui.py ../prototipo-treehouse/treehouse.html
import io,re,sys
src=sys.argv[1]
s=io.open(src,encoding='utf-8').read()
def rep(o,n):
    global s
    assert s.count(o)==1,o[:80]
    s=s.replace(o,n)
rep('<link rel="preconnect" href="https://fonts.googleapis.com">\n','')
rep('<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>\n','')
s=re.sub(r'<link rel="stylesheet" href="https://fonts.googleapis.com/css2[^"]*">','<link rel="stylesheet" href="fonts/fonts.css">',s,count=1)
s=re.sub(r'<script src="https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js"></script>','<script src="vendor/three.min.js"></script>',s)
s=re.sub(r'<script src="https://cdn.jsdelivr.net/npm/three@0.128.0/examples/js/[a-z]+/([A-Za-z]+\.js)"></script>',r'<script src="vendor/\1"></script>',s)
assert 'cdn.jsdelivr' not in s and 'cdnjs' not in s and 'googleapis' not in s
a=s.index('<script>/* texturas');b=s.index('</script>',s.index('<script>/* rinc'))+9
s=s[:a]+'<script>const MCT={};</script>'+s[b:]
# sin imágenes de terceros en la foto de Modrinth: capturas de galería e íconos (RGBA) los baja la app en vivo con sus URLs
a=s.index('const MRD=');b=s.index('</script>',a)
m=s[a:b]
g=m.find('"gal":{')
if g>=0:
    depth=0;k=g+6
    for k in range(g+6,len(m)):
        if m[k]=='{':depth+=1
        elif m[k]=='}':
            depth-=1
            if depth==0:break
    m=m[:g]+'"gal":{}'+m[k+1:]
m=re.sub(r'"[A-Za-z0-9+/=]{64,}"','null',m)
s=s[:a]+m+s[b:]
assert 'data:image/jpeg' not in s
assert 'data:image/png;base64' not in s
# el código grande del prototipo espera a las texturas
i=s.index("<script>\n(()=>{\n'use strict';")
s=s[:i]+'<script type="text/treehouse" id="bosque">'+s[i+8:]
# lo que la parte real necesita del 3D: obra que espera a la instalación, cartel con el paso de verdad, jugadores del ping
rep("if(now>this.buildEnd){this.state='built';","if(now>this.buildEnd&&!this.esperando){this.state='built';")
rep("this.setLit(!!this.online||this.kind==='solo');refreshSign(this);toast(","this.setLit(!!this.online||this.kind==='solo');refreshSign(this);if(!this.callado)toast(")
rep("[steps[st],50,UI,soft,'700']","[h.paso||steps[st],50,UI,soft,'700']")
rep("${(h.faces||[]).length}/${h.slots||10}","${h.jug!=null?h.jug:(h.faces||[]).length}/${h.slots||10}")
rep("houses[1].build({kind:'server',name:'The Claim',online:true,ver:'NeoForge 1.21.1',faces:['mati']},true);\nhouses[3].build({kind:'solo',name:'Mundo de Juan',day:143,last:'ayer'},true);\n","")
# el cartel de las casas de mundo y de pack dice lo suyo (Día N · jugaste ayer, o el pack)
rep("if(h.kind==='solo'){t=`Día ${h.day} · ${h.last}`}","if(h.linea){t=h.linea}else if(h.kind==='solo'){t=`Día ${h.day} · ${h.last}`}")
# el bosque crece: los árboles salen de cuántas casas hubo la última vez (6 a 14)
rep("""const TREES=[
  {sp:'oak',x:0,z:-3},{sp:'spruce',x:24,z:-6},{sp:'birch',x:48,z:-3},
  {sp:'darkoak',x:72,z:-6},{sp:'acacia',x:96,z:-3},{sp:'cherry',x:120,z:-6},
];""","""const TREES=(()=>{const SP=['oak','spruce','birch','darkoak','acacia','cherry'];let n=6;
  try{n=Math.min(14,Math.max(6,+localStorage.getItem('th-arboles')||6))}catch(e){}n+=n%2;
  return Array.from({length:n},(_,k)=>({sp:SP[k%6],x:k*24,z:k%2?-6:-3}))})();""")
rep("const X0=-44,X1=168,Z0=-56,Z1=27;","const X0=-44,X1=TREES[TREES.length-1].x+48,Z0=-56,Z1=27;")
# mientras se juega y Treehouse no es la ventana de adelante, el bosque no se dibuja: no le saca placa de video al juego
rep("function frame(now){requestAnimationFrame(frame);","let TH_DORMIR=()=>false,TH_FPS=()=>0,TH_ULT=0;\nfunction frame(now){if(TH_DORMIR()){setTimeout(()=>requestAnimationFrame(frame),700);return}requestAnimationFrame(frame);{const f=TH_FPS();if(f&&now-TH_ULT<1000/f-4)return;TH_ULT=now}")
# el cartel del server que duerme (el portero del panel lo prende cuando alguien entra)
rep("else{dot='#6b5d4c';t=`${h.ver} · apagado`}","else if(h.dormido){dot='#8fa6c9';t=`${h.ver} · durmiendo`}else{dot='#6b5d4c';t=`${h.ver} · apagado`}")
# el taller con lo de Modrinth: parches en herramientas/parches-taller.txt (<<<< viejo ==== nuevo >>>>)
for o,n in re.findall(r'<<<<\n(.*?)\n====\n(.*?)\n>>>>',io.open('herramientas/parches-taller.txt',encoding='utf-8').read(),re.S):
    rep(o,n)
real='\n'.join(io.open('fuente/'+f,encoding='utf-8').read() for f in ['real.js','casa.js','cuenta.js','construir.js','taller.js','deposito.js','inicio.js'])
assert '</script' not in real.lower()
rep("requestAnimationFrame(frame);\n})();","requestAnimationFrame(frame);\n"+real+"\n})();")
s=s.rstrip()+'\n<script src="arranque.js"></script>\n'
s=s.replace('<title>Treehouse · prototipo</title>','<title>Treehouse</title>')
rep('<div id="proto">prototipo · nada de esto hace algo de verdad</div>','')
# Tellurion (taller del relojero) como cara de Treehouse: solo si se arma con TELLURION=1; si no, queda el bosque de siempre
import os,shutil
if os.environ.get('TELLURION')=='1':
    puente=io.open('tellurion/puente-bosque.js',encoding='utf-8').read()
    assert '</script' not in puente.lower()
    rep("function frame(now){if(TH_DORMIR())","function frame(now){if(TEL_QUIETO()){telTick(now);return}if(TH_DORMIR())")
    rep(real+"\n})();",real+"\n"+puente+"\n})();")
    css=io.open('tellurion/tellurion.css',encoding='utf-8').read()
    html=io.open('tellurion/tellurion.html',encoding='utf-8').read()
    rep('<title>Treehouse</title>','<title>Tellurion</title>')
    # el taller no dibuja el bosque: sobran lugares (hasta 60) para que un mundo nuevo nunca quede escondido en "más casas"
    rep("try{n=Math.min(14,Math.max(6,+localStorage.getItem('th-arboles')||6))}catch(e){}n+=n%2;","try{n=Math.min(60,Math.max(6,+localStorage.getItem('th-arboles')||6)+6)}catch(e){}n+=n%2;")
    rep("function pedirArboles(n){n=Math.min(14,","function pedirArboles(n){n=Math.min(54,")
    # el bosque casi nunca dibuja en Tellurion: su lienzo WebGL sin antialias (MSAA) ni GPU de alto consumo
    rep("const renderer=new THREE.WebGLRenderer({canvas,antialias:true,powerPreference:'high-performance'});","const renderer=new THREE.WebGLRenderer({canvas,antialias:false,powerPreference:'low-power'});renderer.debug.checkShaderErrors=false;")
    # el taller viejo (bosque y sala de mods) no se muestra en Tellurion: sus mallas se arman solo si se llega a entrar (ahorra ~0,6 s al abrir)
    for m in ["meshTypes(['ground','path','sand','bed','dirt','stone','mossy',...Object.keys(WOODS).flatMap(k=>['log_'+k,'leaf_'+k])],k=>MAT[k]);",
              "meshTypes(['r_floor','r_wall','r_panel','r_root','r_pillar','r_ceil','r_shelf'],k=>({r_floor:spruceP,r_wall:MAT.planks_oak,r_panel:MAT.planks_birch,r_root:oakLog,r_pillar:MAT.log_spruce,r_ceil:spruceP,r_shelf:MAT.bookshelf})[k]);"]:
        rep(m,"(window.__telMallas=window.__telMallas||[]).push(()=>"+m[:-1]+");")
    rep('<canvas id="gl" aria-label="Bosque de Treehouse">','<canvas id="gl" aria-label="Taller de Tellurion">')
    rep('<canvas id="gl"','<link rel="stylesheet" href="tellurion/fonts.css">\n<style>'+css+'</style>\n'+html+'\n<canvas id="gl"')
    s=s.replace('<script src="arranque.js"></script>','<script type="importmap">{"imports":{"three":"./tellurion/vendor/three170/three.module.min.js","three/addons/":"./tellurion/vendor/three170/addons/","three/examples/jsm/":"./tellurion/vendor/three170/addons/","skinview3d":"./tellurion/vendor/skinview3d/skinview3d.js","skinview-utils":"./tellurion/vendor/skinview-utils/index.js"}}</script>\n<script src="arranque.js"></script>\n<script type="module" src="tellurion/puente.js"></script>')
    if os.path.isdir('ui/tellurion'): shutil.rmtree('ui/tellurion')
    shutil.copytree('tellurion','ui/tellurion',ignore=shutil.ignore_patterns('puente-bosque.js','tellurion.css','tellurion.html','*.md'))
    print('con Tellurion')
elif os.path.isdir('ui/tellurion'): shutil.rmtree('ui/tellurion')
io.open('ui/index.html','w',encoding='utf-8',newline='').write(s)
print('ui/index.html',len(s)//1024,'KB')
