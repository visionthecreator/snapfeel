<p align="center"><img src="assets/icon-128.png" width="96" alt=""></p>

<h1 align="center">Snapfeel</h1>
<p align="center"><b>Sentí tus alineaciones.</b> Respuesta háptica para Figma Design con el Logitech MX Master 4.</p>
<p align="center"><a href="README.md">English</a> · <b>Español</b></p>

<p align="center"><img src="docs/images/demo.gif" width="720" alt="Animación: se arrastra una tarjeta en Figma y, cuando se alinea con las otras, el mouse vibra."></p>

Cuando movés algo en Figma y se alinea con otro objeto, con el centro de un frame, con una columna de
la grilla o con una guía, tu **MX Master 4 da una pequeña vibración** bajo el pulgar.
Sentís la alineación sin tener que buscar las líneas rosas.

- Gratis y de código abierto (MIT). Sin cuenta, sin seguimiento: nada sale de tu computadora.
- Para la app de escritorio de Figma en **Mac** y **Windows**. (El arranque automático es solo para Mac.)
- No modifica tus archivos: Snapfeel solo lee posiciones mientras movés cosas.

> [!NOTE]
> **Próximamente en Figma Community.** Snapfeel está en revisión de Figma. Hasta que lo aprueben,
> instalalo desde esta página: es el mismo plugin y es gratis.

> Snapfeel es un proyecto personal e independiente de Vision. No está hecho, afiliado ni respaldado por Figma ni por Logitech.

## Elegí tu computadora

| | Mac | Windows |
|---|---|---|
| **Descarga** | **[Snapfeel.dmg](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel.dmg)** | **[Snapfeel-Community.zip](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel-Community.zip)** |
| **Cómo arranca** | Solo, en todos los archivos | Lo iniciás una vez en cada archivo que abrís |
| **Pasos** | [Paso 1](#1-activar-la-vibración-para-apps-hapticwebplugin) y después [Mac](#2-instalar-en-mac) | [Paso 1](#1-activar-la-vibración-para-apps-hapticwebplugin) y después [Windows](#2-instalar-en-windows) |

## Qué necesitás

| | |
|---|---|
| **Mouse** | **Logitech MX Master 4** o **MX Master 4 para Mac**. Son los únicos de Logitech con motor háptico; los demás (MX Master 3S, MX Anywhere…) no pueden vibrar. |
| **Logi Options+** | La app gratuita de Logitech para el mouse. [Descargar](https://www.logitech.com/software/logi-options-plus.html) |
| **App de escritorio de Figma** | No sirve la versión del navegador. [Descargar](https://www.figma.com/downloads/) |
| **Computadora** | Mac con macOS 13 Ventura o posterior (Apple silicon o Intel), o Windows 10/11. |

## Instalación

### 1. Activar la vibración para apps (HapticWebPlugin)

Este paso es igual en Mac y en Windows. *Haptic Web Plugin* es un complemento gratuito de Logi Options+
que permite que apps como Snapfeel hagan vibrar el mouse.

**1.** Abrí **Logi Options+**, hacé clic en tu **MX Master 4** y elegí **Respuesta háptica** ①.
Después hacé clic en el recuadro **Respuesta háptica** que está junto al mouse ②.

<img src="docs/images/logi-1-haptic-feedback.png" width="720" alt="Logi Options+, página del MX Master 4: 1, Respuesta háptica en el menú de la izquierda; 2, el recuadro Respuesta háptica sobre el mouse.">

**2.** En el panel que se abre, fijate que **Respuesta háptica** esté activada. Abrí **Activar háptica para
complementos de aplicaciones** y hacé clic en **Instalar y desinstalar complementos** ③.

<img src="docs/images/logi-2-install-plugins.png" width="720" alt="Panel de respuesta háptica: 3, Instalar y desinstalar complementos.">

**3.** Hacé clic en **Descubre más opciones en Marketplace** ④, buscá **Haptic Web Plugin** e instalalo.

<img src="docs/images/logi-3-marketplace.png" width="720" alt="Lista de complementos: 4, el botón de Marketplace abajo. Haptic Web Plugin aparece ahí una vez instalado.">

Cuando termina, **Haptic Web Plugin** aparece en la lista, como en la imagen.

**¿No lo encontrás en el Marketplace?** Descargá `HapticWeb.lplug4` desde las
[versiones de HapticWebPlugin](https://github.com/Fallstop/HapticWebPlugin/releases/latest) y abrilo con doble clic.

**¿Querés comprobarlo?** Entrá a [haptics.jmw.nz](https://haptics.jmw.nz) y probá una vibración.

### 2. Instalar en Mac

**1. Descargá** **[Snapfeel.dmg](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel.dmg)**, abrilo
y arrastrá **Snapfeel Helper** a **Aplicaciones**.

<img src="docs/images/mac-1-drag-to-applications.png" width="560" alt="Ilustración: arrastrar Snapfeel Helper a la carpeta Aplicaciones.">

**2. Abrilo por primera vez.** En **Aplicaciones**, hacé doble clic en **Snapfeel Helper**. macOS avisa que
no puede verificar la app. Es normal en apps gratuitas que no están registradas con Apple
([por qué, en inglés](docs/FAQ.md#why-does-macos-warn-the-first-time)). Se hace una sola vez:

- Hacé clic en **OK** o **Listo** (*Done*) ①, no en *Mover a la papelera*.
- Abrí el menú Apple → **Configuración del Sistema** → **Privacidad y seguridad** y bajá hasta *Seguridad*.
- Junto a «Snapfeel Helper», hacé clic en **Abrir igualmente** (*Open Anyway*) ② y escribí la contraseña de tu Mac.

<img src="docs/images/mac-2-open-anyway.png" width="720" alt="Ilustración: 1, clic en Done en el aviso; 2, clic en Open Anyway en Privacidad y seguridad.">

(Según la versión y el idioma de macOS, los nombres pueden variar un poco.)

**3. Seguí la ventana de configuración.** Se abre sola y cada paso se pone **verde** cuando está listo.
El paso 1 de esa ventana es el que ya hiciste.

<img src="docs/images/setup-window.png" width="560" alt="Ventana de configuración de Snapfeel con tres pasos: vibración en Logi Options+, permiso de Accesibilidad y plugin en Figma.">

**4. Dale el permiso de Accesibilidad.** En la ventana de configuración hacé clic en **Allow…** y después
activá **Snapfeel Helper** en la lista. Le permite abrir por vos el menú Plugins de Figma
([por qué, en inglés](docs/FAQ.md#why-does-the-helper-need-accessibility)).

<img src="docs/images/mac-3-accessibility.png" width="560" alt="Ilustración: activar el interruptor de Snapfeel Helper en Accesibilidad.">

**5. Agregá el plugin a Figma.** Se hace una sola vez:

- Abrí cualquier archivo de diseño en la app de escritorio de Figma.
- En la barra de menú elegí **Plugins** ① → **Development** ② → **Import plugin from manifest…** ③.
  Se abre una ventana que pide un archivo.
- En la ventana de configuración de Snapfeel hacé clic en **Show Plugin File**. El Finder muestra un
  archivo llamado `manifest.json`.
- Arrastrá ese archivo a la ventana de Figma y hacé clic en **Abrir**.

<img src="docs/images/figma-import-manifest.png" width="560" alt="Menú de Figma: 1, Plugins; 2, Development; 3, Import plugin from manifest.">

**6. Probalo.** En un archivo de Figma, arrastrá un objeto hasta que se alinee con otro: vas a sentir la vibración.

Desde ahora Snapfeel arranca solo en todos los archivos. En la barra de menú queda un ícono de una mano:
desde ahí activás o desactivás la vibración, ves el estado o volvés a abrir la configuración.

### 2. Instalar en Windows

No hace falta Figma Community: la app de escritorio de Figma puede cargar el plugin desde una carpeta.

> [!IMPORTANT]
> Todo lo que usa Snapfeel es compatible con Windows, pero todavía no pudimos probar estos pasos en una
> PC con Windows. Si algo no coincide, [avisanos](https://github.com/visionthecreator/snapfeel/issues).

**1. Descargá** **[Snapfeel-Community.zip](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel-Community.zip)**.

**2. Descomprimilo en una carpeta que vayas a conservar**, por ejemplo `Documentos\Snapfeel`: clic derecho en
el archivo → **Extraer todo…**. Figma lee el plugin desde esa carpeta, así que después no la borres ni la muevas.
Adentro hay tres archivos; el que necesitás es `manifest.json`.

<img src="docs/images/windows-unzipped-folder.png" width="640" alt="Ilustración: la carpeta Snapfeel descomprimida con code.js, manifest.json y ui.html. manifest.json está resaltado.">

**3. Agregalo a Figma.** Se hace una sola vez. Abrí cualquier archivo de diseño en la app de escritorio, hacé clic
en el **logo de Figma** (arriba a la izquierda) → **Plugins** → **Development** →
**Import plugin from manifest…** y elegí ese `manifest.json`.

**4. Inicialo.** En cada archivo que abras: logo de Figma → **Plugins** → **Development** ① → **Snapfeel** ② →
**Run in background** ③.

<img src="docs/images/figma-run-in-background.png" width="720" alt="Menú de Figma, capturado en una Mac: 1, Development; 2, Snapfeel; 3, Run in background.">

(Captura hecha en una Mac; en Windows las mismas opciones están dentro del menú del logo de Figma.)

**5. Probalo.** Arrastrá un objeto hasta que se alinee con otro: vas a sentir la vibración.

Esto también sirve en Mac si preferís no instalar la app auxiliar.

## Uso

- **Diseñá como siempre.** Mové o cambiá el tamaño de los objetos; el mouse vibra cuando se alinea un borde o un centro.
- **Indicador:** mientras Snapfeel funciona, hay un indicador chiquito abajo a la derecha. Podés arrastrarlo desde
  su barra superior y recuerda el lugar. Con clic en **Settings** se abre el panel.

<img src="docs/images/snapfeel-panel.png" width="330" alt="Panel de Snapfeel: 1, interruptor; 2, botón Test; 3, alineaciones y su vibración; 4, tolerancia y pausa.">

| | Qué hace |
|---|---|
| ① **Interruptor** | Activa o desactiva la vibración. El **–** de al lado achica el panel. |
| ② **Test** | Manda una vibración. El punto junto a *Snapfeel* está **verde** cuando el mouse está conectado. |
| ③ **Alignments** | Elegís qué alineaciones sentís y qué vibración tiene cada una. |
| ④ **Tolerance y Cooldown** | Qué tan cerca cuenta como alineado, y el tiempo mínimo entre vibraciones. |

Los ajustes se guardan y valen para todos tus archivos.

## ¿No vibra?

1. Abrí **Logi Options+**: tiene que estar funcionando.
2. En el panel de Snapfeel, hacé clic en **Test**.
   - **Lo sentís:** está todo bien. Fijate que la alineación que esperás esté activada.
   - **No lo sentís y el punto está rojo:** repetí el [paso 1](#1-activar-la-vibración-para-apps-hapticwebplugin).
3. ¿Sigue sin vibrar? Mirá la [guía de problemas (en inglés)](docs/TROUBLESHOOTING.md).

## Actualizar

- **App de Mac:** busca versiones nuevas una vez por día y pregunta antes de instalar. También podés usar el ícono de la
  barra de menú → **Check for Updates…**. Se conservan los ajustes y permisos, y el plugin de Figma se actualiza con ella.
- **Windows, o sin la app auxiliar:** descargá el nuevo [Snapfeel-Community.zip](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel-Community.zip)
  y reemplazá los archivos en la misma carpeta. Después volvé a iniciar Snapfeel en Figma.

## Desinstalar

- **App de Mac:** ícono de la barra de menú → **Uninstall Snapfeel Helper…**. Quita la app, su inicio automático, sus
  ajustes y su permiso de Accesibilidad.
- **Plugin:** en Figma, **Plugins → Manage plugins**, buscá Snapfeel y quitalo. En Windows, después borrá la carpeta.
- **HapticWebPlugin:** en Logi Options+, *Respuesta háptica → Instalar y desinstalar complementos*.

## Ayuda y privacidad

- [Solución de problemas](docs/TROUBLESHOOTING.md), [preguntas frecuentes](docs/FAQ.md) y [limitaciones](docs/LIMITATIONS.md) (en inglés).
- ¿Encontraste un error? [Contanos](https://github.com/visionthecreator/snapfeel/issues); podés escribir en español.
- Snapfeel no recopila nada. Solo se comunica con programas de tu propia computadora; la app de Mac además consulta
  GitHub una vez por día para ver si hay una versión nueva, y podés desactivarlo. Más detalles en [PRIVACY.md](PRIVACY.md).

## Licencia

[MIT](LICENSE) © 2026 Vision. Usa [HapticWebPlugin](https://github.com/Fallstop/HapticWebPlugin), de Jasper M-W (MIT).
Figma es una marca de Figma, Inc. Logitech, Logi, MX Master y Logi Options+ son marcas de Logitech.
