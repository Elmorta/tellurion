# Notas de versión

## Tellurion 0.6.0 — más libre, y todo se puede importar (pre-release)

**Importar**
- Botón **Importar** en la barra, y también podés soltar archivos o carpetas en cualquier parte de la ventana: reconoce solo qué es cada cosa.
- Mods (.jar), resource packs, shaders y datapacks sueltos. Si el archivo está en Modrinth lo enlaza, para poder actualizarlo después; si un .jar no está, te avisa.
- Modpacks: .mrpack, el .zip de CurseForge, y los de Prism, MultiMC, ATLauncher, GDLauncher, CurseForge App, Modrinth App y el launcher oficial. Busca solo los launchers instalados y ofrece traer lo que tengan. Solo los lee: se copia todo y el original queda como estaba.
- Mundos: un .zip o una carpeta, a un mundo nuevo o a uno que ya tenés.
- Listas de mods en texto o .txt (van a "Pegar lista de mods").
- Links de Modrinth y CurseForge (de CurseForge busca el mismo proyecto en Modrinth), y archivos de GitHub, GitLab y cdn.modrinth.com, los dominios que permite el formato .mrpack. De otros sitios no baja nada.

**Más libre: avisa, pero no prohíbe**
- Los conflictos entre mods son avisos: el botón dice "Crear igual" en vez de quedar bloqueado.
- Las dependencias se pueden sacar, con un aviso de quién las necesitaba.
- Cualquier versión de un mod, también betas, alfas y las que no dicen que anden con tu Minecraft ("no probada"). En la búsqueda, "Mostrar también lo que no dice que ande".
- Versiones de Minecraft: también snapshots y las viejas, con un filtro. Probadas hasta el menú: la última snapshot (con Java 25), 1.12.2 y 1.8.9 (con Java 8). Cada una baja sola el Java que pide; las que piden Java 8 ya no se abren con uno más nuevo.
- **Avanzado**, en el panel de cada mundo: argumentos de Java y del juego, tamaño de la ventana, Java propio, la carpeta del juego donde quieras, y los archivos de config editables desde la app (o abrir la carpeta).

## Tellurion 0.5.0 — pegar una lista de mods (pre-release)
**Antes de instalar**
- El instalador **no tiene firma de código**: Windows va a mostrar "Windows protegió tu PC" (SmartScreen). Tocá **Más información → Ejecutar de todas formas**. Las actualizaciones sí van firmadas.
- Sigue siendo **pre-release**: todavía no se probó en una PC limpia.

**Nuevo: "Pegar lista de mods" en el creador**
- En "Tu modpack" hay un botón para pegar una lista: un mod por renglón, separados por comas o con viñetas. Sirven nombres, links de Modrinth o de CurseForge y nombres de archivos .jar.
- Cada uno se busca en Modrinth para tu versión y tu loader y se agrega solo, con lo que necesita.
- El resultado va renglón por renglón: agregado, dudoso (con un selector para elegir otro) o sin agregar (no existe, o no tiene versión para tu loader: te dice para cuáles sí hay). Los conflictos se marcan en el renglón.
- Listas largas: busca de a 4 a la vez, respeta el límite de Modrinth y muestra una barra de progreso. Hasta 300 mods por lista.
- Al terminar, un chequeo previo: mods que son solo de servidor, conflictos, versiones de prueba y memoria para tantos mods.

**Nuevo: el arreglador de tus mundos**
- En el panel de cada mundo propio hay un botón **Arreglar**, y se abre solo cuando el juego no abre o se cae.
- Revisa los mods sin abrir el juego: dependencias que faltan, mods repetidos, mods de otro loader o de otra versión de Minecraft, mods solo de servidor, conflictos que declara Modrinth, archivos rotos, el Java elegido a mano y la memoria para tantos mods.
- Lee el último crash-report o latest.log (NeoForge, Fabric y Mixin) y ofrece actualizar o desactivar el mod culpable.
- Si el juego no abre, ya no se reabre solo una y otra vez: a lo sumo un reintento (ninguno si el error nombra a un mod) y después se abre el arreglador con el culpable. En Fabric, el error se ve en el arreglador en vez de en una ventana que dejaba el juego colgado.
- Cada arreglo dice qué hace en palabras simples. Antes de tocar nada guarda cómo estaban los mods (**Volver como estaba**), y nunca borra: lo que saca va a la carpeta `mods-desactivados`.

## Tellurion 0.4.0 — creador de modpacks (pre-release)
**Antes de instalar**
- El instalador **no tiene firma de código**: Windows va a mostrar "Windows protegió tu PC" (SmartScreen). Tocá **Más información → Ejecutar de todas formas**. Las actualizaciones sí van firmadas.
- Sigue siendo **pre-release**: todavía no se probó en una PC limpia.

**Nuevo: "Nuevo mundo" abre un creador de modpacks**
- Paso 1: nombre, ícono (un ítem del juego), versión de Minecraft y tipo de mundo (Sin mods, NeoForge, Fabric o Quilt). La versión del loader se elige sola. Opciones avanzadas plegadas: memoria y Java.
- Paso 2: buscador de Modrinth con pestañas Mods, Resource packs, Shaders y Datapacks, filtros por categoría y orden por descargas o actualización. Solo muestra lo que anda con tu versión y tu loader.
- Al costado, "Tu modpack": lo elegido, el tamaño total, quitar o cambiar de versión. Las dependencias se suman solas y los conflictos se avisan antes de crear.
- Packs listos para empezar: Rendimiento, Shaders y Calidad de vida (mods populares de Modrinth).
- Crear: barra de progreso; cada archivo se baja de Modrinth y se revisa que llegue entero (si se corta, reintenta). Al terminar, Jugar. También exporta e importa .mrpack.
- Se maneja con teclado (Tab y flechas).

**Límites conocidos**
- Los datapacks que aparecen son los que vienen también como mod (así andan en todos los mundos).
- CurseForge no está como fuente de búsqueda: su API pide una clave por app. Los .zip exportados de CurseForge se siguen importando.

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
