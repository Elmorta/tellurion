# Notas de versión

## Tellurion 0.3.1 — se ve como Minecraft (pre-release)
**Antes de instalar**
- El instalador **no tiene firma de código**: Windows va a mostrar "Windows protegió tu PC" (SmartScreen). Tocá **Más información → Ejecutar de todas formas**. Las actualizaciones sí van firmadas.
- Sigue siendo **pre-release**: todavía no se probó en una PC limpia.

**Cambios**
- Paneles, botones, campos de texto y la letra salen del propio juego (se leen del Minecraft que baja la app; no vienen con Tellurion).
- Skins de fábrica: las 9 de Minecraft (Steve, Alex y las demás). Visor 3D de la skin en el panel de la cuenta (skinview3d).
- Las opciones de encendido/apagado son botones "Sí/No", como en el juego.
- Logo nuevo: el globo de Pixelarticons (MIT).
- Taller de respaldo (sin juego bajado todavía) liso, sin dibujos.

## Tellurion 0.3.0 — primera versión pública (pre-release)
Tellurion es la cara nueva de Treehouse: los mundos viven en la estantería de un taller de relojero en 3D.

**Antes de instalar**
- El instalador **no tiene firma de código**: Windows va a mostrar "Windows protegió tu PC" (SmartScreen). Tocá **Más información → Ejecutar de todas formas**. Las actualizaciones sí van firmadas.
- Es una **pre-release**: todavía no se probó en una PC limpia. Si algo falla al instalar o la primera vez, contalo en los Issues del repo.

**Nuevo**
- Taller 3D con texturas de Minecraft, leídas del juego que baja cada usuario (no vienen con la app). Sin juego bajado o sin WebGL, un taller de respaldo dibujado por la app.
- Nuevo mundo en un solo panel: crear el tuyo, Pack de Modrinth, importar (CurseForge, Prism, .mrpack, un mundo suelto) o el servidor de un amigo.
- Paneles en madera oscura y latón, estados claros ("Prendido. No hay nadie adentro.", "conexión buena (40 ms)").
- Tellurion es una app aparte de Treehouse: se instala con su propio nombre y solo se actualiza desde su canal. Una versión de Treehouse nunca la pisa.

**Más seguro**
- La ventana solo carga código propio (CSP estricta).
- "Abrir carpeta" solo abre carpetas, páginas https y archivos de texto o imagen; nunca un ejecutable.
- El link del servidor de un amigo (con usuario y clave) ya no aparece en la lista de procesos.
- Las descargas nunca pasan de https a http.
- El instalador no lleva datos de quien lo compiló.

**Más firme**
- Mods del servidor: si se corta internet, sigue desde donde quedó y nunca deja un mod a medias ni pisa el que andaba.
- Descargas con hasta 3 intentos ante cortes o errores del servidor.
- Actualizar: baja primero y, si mientras tanto abriste el juego, espera a que lo cierres.
- "Cortar" una instalación ya no cierra el juego si estaba abierto.
- Las búsquedas y listados pesados ya no congelan la ventana.
