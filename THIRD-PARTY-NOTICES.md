# Avisos de terceros

Tellurion incluye estas obras de terceros. Su licencia sigue siendo la de cada autor.

Minecraft es marca de Mojang Studios. Tellurion no está afiliado a Mojang ni a Microsoft. Las texturas de Minecraft que se ven en el taller no vienen con la app: se leen del Minecraft que baja cada usuario.


## Lo que Tellurion NO trae adentro
- **Minecraft** (marca, texturas, modelos y sonidos de Mojang/Microsoft): no se incluye nada. La app baja el juego de los servidores oficiales y lee los bloques y texturas del `client.jar` en tu compu, en el momento. También salen de ahí, en el momento, las skins de fábrica (Steve, Alex y las demás) y los sprites de la interfaz (botones, campos de texto, fondo de inventario, pestañas, slider, barra de experiencia y la lupa del buscador), los íconos de ítems que se eligen para cada mundo y la letra. Tellurion no trae skins ni dibujos propios.
- **Modrinth**: la lista de mods que viene incorporada tiene solo datos públicos de su API (nombre, autor, descripción corta, descargas). Los íconos y capturas se bajan de Modrinth al momento.
- **Referencias de uso, sin código**: el creador de mundos (`tellurion/creador.js`) toma como referencia el flujo de crear instancia y agregar contenido de Modrinth App y el diálogo "Agregar mods" de Prism Launcher. Las dos son GPL: no se copió código, textos ni imágenes de ellas.

## three.js (MIT)
Copyright 2010-2024 Three.js Authors. Licencia MIT, mismo texto que el archivo `LICENSE` de este repositorio, con este aviso de copyright. Incluye `OrbitControls` y `FXAAShader` de sus ejemplos (misma licencia).

## skinview3d y skinview-utils (MIT)
Copyright (c) 2014-2018 Kent Rasmussen; Copyright (c) 2017-2022 Haowei Wen, Sean Boult and contributors. https://github.com/bs-community/skinview3d — el modelo del jugador del taller y el visor de la skin. Licencias en `tellurion/vendor/skinview3d/LICENSE` y `tellurion/vendor/skinview-utils/LICENSE`.

## opentype.js (MIT)
Copyright (c) 2020 Frederik De Bleser. https://github.com/opentypejs/opentype.js — arma en el momento la letra de Minecraft a partir de los mapas de bits del jar del usuario (`tellurion/letra-mc.js`). Licencia en `tellurion/vendor/opentype/LICENSE`.

## Pixelarticons (MIT)
Copyright (c) 2019 Gerrit Halfmann. https://github.com/halfmage/pixelarticons — los íconos de cerrar, agregar, desplegar, tilde (`check`) y advertencia (`warning-diamond`) (`tellurion/iconos`) y el logo de Tellurion (el ícono `globe`, en blanco con la sombra del texto de Minecraft: `docs/logo`, `src-tauri/icons-tellurion`). Licencia en `tellurion/iconos/LICENSE-pixelarticons`.

## Fuentes (SIL Open Font License 1.1)
- **Pixelify Sans**: Copyright 2021 The Pixelify Sans Project Authors (https://github.com/eifetx/Pixelify-Sans)
- **Patrick Hand**: Copyright (c) 2010-2012 Patrick Wagesreiter (mail@patrickwagesreiter.at)
- **Atkinson Hyperlegible**: Copyright 2020 Braille Institute of America, Inc.

Las tres se distribuyen bajo esta licencia:

```
-----------------------------------------------------------
SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007
-----------------------------------------------------------

PREAMBLE
The goals of the Open Font License (OFL) are to stimulate worldwide
development of collaborative font projects, to support the font creation
efforts of academic and linguistic communities, and to provide a free and
open framework in which fonts may be shared and improved in partnership
with others.

The OFL allows the licensed fonts to be used, studied, modified and
redistributed freely as long as they are not sold by themselves. The
fonts, including any derivative works, can be bundled, embedded,
redistributed and/or sold with any software provided that any reserved
names are not used by derivative works. The fonts and derivatives,
however, cannot be released under any other type of license. The
requirement for fonts to remain under this license does not apply
to any document created using the fonts or their derivatives.

DEFINITIONS
"Font Software" refers to the set of files released by the Copyright
Holder(s) under this license and clearly marked as such. This may
include source files, build scripts and documentation.

"Reserved Font Name" refers to any names specified as such after the
copyright statement(s).

"Original Version" refers to the collection of Font Software components as
distributed by the Copyright Holder(s).

"Modified Version" refers to any derivative made by adding to, deleting,
or substituting -- in part or in whole -- any of the components of the
Original Version, by changing formats or by porting the Font Software to a
new environment.

"Author" refers to any designer, engineer, programmer, technical
writer or other person who contributed to the Font Software.

PERMISSION & CONDITIONS
Permission is hereby granted, free of charge, to any person obtaining
a copy of the Font Software, to use, study, copy, merge, embed, modify,
redistribute, and sell modified and unmodified copies of the Font
Software, subject to the following conditions:

1) Neither the Font Software nor any of its individual components,
in Original or Modified Versions, may be sold by itself.

2) Original or Modified Versions of the Font Software may be bundled,
redistributed and/or sold with any software, provided that each copy
contains the above copyright notice and this license. These can be
included either as stand-alone text files, human-readable headers or
in the appropriate machine-readable metadata fields within text or
binary files as long as those fields can be easily viewed by the user.

3) No Modified Version of the Font Software may use the Reserved Font
Name(s) unless explicit written permission is granted by the corresponding
Copyright Holder. This restriction only applies to the primary font name as
presented to the users.

4) The name(s) of the Copyright Holder(s) or the Author(s) of the Font
Software shall not be used to promote, endorse or advertise any
Modified Version, except to acknowledge the contribution(s) of the
Copyright Holder(s) and the Author(s) or with their explicit written
permission.

5) The Font Software, modified or unmodified, in part or in whole,
must be distributed entirely under this license, and must not be
distributed under any other license. The requirement for fonts to
remain under this license does not apply to any document created
using the Font Software.

TERMINATION
This license becomes null and void if any of the above conditions are
not met.

DISCLAIMER
THE FONT SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO ANY WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT
OF COPYRIGHT, PATENT, TRADEMARK, OR OTHER RIGHT. IN NO EVENT SHALL THE
COPYRIGHT HOLDER BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
INCLUDING ANY GENERAL, SPECIAL, INDIRECT, INCIDENTAL, OR CONSEQUENTIAL
DAMAGES, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF THE USE OR INABILITY TO USE THE FONT SOFTWARE OR FROM
OTHER DEALINGS IN THE FONT SOFTWARE.
```
