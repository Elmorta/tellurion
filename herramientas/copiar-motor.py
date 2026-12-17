# Trae la lógica del launcher viejo (E:\superLauncher) a motor/, tal cual.
# Único cambio: jugar.ps1 carga motor/puente.ps1 justo antes de su flujo principal, si Treehouse se lo pide
# (TREEHOUSE_PUENTE). Así lo que escribía en la consola o preguntaba por teclado le llega a Treehouse.
# Uso: python -I herramientas/copiar-motor.py E:\superLauncher
import io,sys,os,shutil
viejo=sys.argv[1]
for n in ['mods-por-ftp.ps1','arreglar-modpack.ps1']:
    shutil.copyfile(os.path.join(viejo,n),os.path.join('motor',n))
s=io.open(os.path.join(viejo,'jugar.ps1'),encoding='utf-8-sig',newline='').read()
ancla='# ======================================================================= main ==='
assert s.count(ancla)==1
gancho='# Treehouse: lo que se escribia en la consola le llega a Treehouse (motor/puente.ps1)\r\nif ($env:TREEHOUSE_PUENTE) { . $env:TREEHOUSE_PUENTE }\r\n\r\n'
s=s.replace(ancla,gancho+ancla)
# con BOM: PowerShell 5.1 lee los .ps1 sin BOM como ANSI
io.open(os.path.join('motor','jugar.ps1'),'w',encoding='utf-8-sig',newline='').write(s)
print('ok')
