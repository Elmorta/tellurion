<img src="docs/logo/globo-1024.png" alt="" width="96">

# Tellurion

Un launcher de Minecraft para jugar con tus amigos sin pelearte con mods, versiones ni Java.

Tus mundos están en la estantería de un taller de relojero. Elegís uno, tocás **Jugar** y Tellurion se encarga del resto: baja Minecraft, el cargador de mods (NeoForge, Fabric, Forge o Quilt), los mods del mundo y el Java que haga falta.

![El taller](docs/capturas/1-taller.png)

## Qué hace
- **Crear un mundo** con o sin mods, eligiendo el cargador y el bioma de tapa.
- **Armar tu propio modpack** en dos pasos: lo básico (nombre, ícono, versión, loader) y el contenido de Modrinth (mods, resource packs, shaders y datapacks), con dependencias automáticas, aviso de conflictos y packs listos para novatos. También podés **pegar una lista de mods** (nombres, links o .jar) y los busca y agrega solos.
- **Importar todo**: soltá en la ventana (o elegí con Importar) mods, packs, mundos, modpacks (.mrpack, CurseForge) e instancias de Prism, MultiMC, ATLauncher, GDLauncher, CurseForge App, Modrinth App o el launcher oficial; también links y listas de mods.
- **Más libre**: los conflictos avisan pero no bloquean, se puede elegir cualquier versión de un mod o de Minecraft (snapshots y viejas), y cada mundo tiene opciones avanzadas (argumentos, resolución, Java, carpeta y archivos de config).
- **Arreglador**: si un mundo no abre, revisa los mods (dependencias, repetidos, otra versión o loader, conflictos, archivos rotos, Java y memoria), lee el último error y lo arregla con un clic; antes guarda cómo estaba y no borra nada.
- **Instalar un modpack de Modrinth** buscándolo por nombre, o **importar** uno de CurseForge, Prism o un `.mrpack`.
- **Entrar al servidor de un amigo** pegando el link que te pasa el dueño: Tellurion baja los mismos mods que tiene el servidor y te avisa cuando cambian.
- **Mods del mundo**: ver, agregar y sacar mods de cada mundo.
- **Copias del mundo, fotos, texturas y shaders** desde el mismo panel.
- **Se actualiza solo**, con instaladores firmados.

![Pack de Modrinth](docs/capturas/2-modrinth.png)
![Nuevo mundo](docs/capturas/3-nuevo-mundo.png)

## Instalar (Windows 10 u 11, 64 bits)
1. Bajá `Tellurion_<versión>_x64-setup.exe` de la página de [Releases](../../releases/latest).
2. Abrilo. Se instala para tu usuario, sin pedir permisos de administrador.
3. Si Windows muestra "Windows protegió tu PC", tocá **Más información → Ejecutar de todas formas**. Aparece porque el instalador todavía no tiene un certificado pago; la app sí va firmada para las actualizaciones.

Necesitás internet la primera vez de cada mundo (para bajar Minecraft y los mods). Si a la compu le falta WebView2, el instalador lo baja solo.

Tellurion no trae nada de Mojang adentro: los bloques y texturas del taller se leen del Minecraft que la app baja de los servidores oficiales. Lo mismo pasa con la interfaz: los botones, los campos de texto y el fondo de los paneles son los del juego, y las skins de fábrica son las 9 de Minecraft (Steve, Alex y compañía). Hasta que eso está (o si la compu no tiene WebGL), se ve un respaldo liso con los objetos como botones.

## Primeros pasos
1. La primera vez te ofrece **Entrar con Microsoft** (la cuenta con la que compraste el juego) o **Jugar sin cuenta**. La contraseña se escribe en la página de Microsoft, nunca en Tellurion.
2. Tocá **Nuevo mundo**: se abre el creador. Elegí nombre, versión y tipo de mundo, sumá mods en el paso 2 y tocá **Crear mundo**. Abajo del paso 1 están las otras formas: **Pack listo de Modrinth**, **Importar** o **Servidor de un amigo**.
3. Tocá **Jugar**. La primera vez tarda unos minutos mientras baja todo; las siguientes arranca enseguida.

Si algo falla, el mundo tiene **Revisar el mundo** y el **Libro de arreglos**, que explican qué pasó y cómo seguir.

## Para dueños de servidor
Tellurion entra a servidores armados con el panel **Armillary** (otro proyecto, también MIT). El panel reparte un link `treehouse://` con todo lo necesario. Cómo se entra a un servidor, paso a paso: `docs/para-amigos.md`.

## Privacidad
Resumen: Tellurion no manda datos de uso a nadie. Detalle completo en [`PRIVACIDAD.md`](PRIVACIDAD.md).

Tellurion no manda datos de uso a nadie. Se conecta solo a lo que hace falta para jugar: Mojang y Microsoft (juego y cuenta), Modrinth (mods), los repositorios de los cargadores, Adoptium (Java), GitHub (actualizaciones) y el servidor de tu amigo. Si compartís un registro para pedir ayuda, se sube a mclo.gs después de tapar tu usuario de Windows, IPs y links con clave.

## Ayuda y reportes
Si algo no anda o tenés una idea, abrí un [Issue](../../issues). Sumá qué pasó, qué esperabas y, si podés, el registro que comparte la app desde **Revisar el mundo** (ya sale sin tu usuario de Windows ni claves).

Tellurion no es un producto oficial de Minecraft. No está aprobado por Mojang ni por Microsoft, ni tiene relación con ellos.

## Compilar
Rust y Node. `bash herramientas/compilar.sh` arma el instalador (Tellurion por defecto; `TELLURION=0` arma la cara vieja, Treehouse). Detalle en `herramientas/`.

## Licencia
MIT (ver `LICENSE`). Fuentes y three.js en `THIRD-PARTY-NOTICES.md`.

Minecraft es marca de Mojang Studios. Tellurion no está afiliado a Mojang ni a Microsoft.
