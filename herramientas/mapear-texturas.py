# Busca en el jar de 1.21.1 de dónde sale cada textura que el prototipo trae embebida (comparando los bytes).
# Uso: python -I herramientas/mapear-texturas.py <prototipo.html> <1.21.1.jar> <salida.json>
import re,io,sys,zipfile,base64,hashlib,json
html,jar,out=sys.argv[1:4]
s=io.open(html,encoding='utf-8').read()
tex={}
for m in re.finditer(r'''["']?([A-Za-z0-9_]+)["']?\s*:\s*["']data:image/png;base64,([A-Za-z0-9+/=]+)["']''',s):
    tex[m.group(1)]=base64.b64decode(m.group(2))
z=zipfile.ZipFile(jar)
porhash={}
for n in z.namelist():
    if n.startswith('assets/minecraft/textures/') and n.endswith('.png'):
        porhash.setdefault(hashlib.sha1(z.read(n)).hexdigest(),[]).append(n)
mapa,faltan={},[]
for k,b in tex.items():
    c=porhash.get(hashlib.sha1(b).hexdigest())
    if c:
        # si hay varias iguales, la que más se parece al nombre
        c.sort(key=lambda p:(k.replace('item_','') not in p, len(p)))
        mapa[k]=c[0]
    else:faltan.append(k)
json.dump(mapa,open(out,'w'),indent=0,sort_keys=True)
print(len(tex),'texturas,',len(mapa),'del jar; no salen tal cual del jar:',faltan)
