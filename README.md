# dotfiles

Configuración de escritorio para **CachyOS + Hyprland + end-4 (illogical-impulse)**.

Este repo contiene **solo lo que va encima de end-4**, no end-4 entero.

## Qué hay aquí

| Carpeta | Contenido |
|---|---|
| `hypr/` | `custom/*.lua` — mis overrides de Hyprland, y `hypridle.conf`. **No** van aquí `monitors.lua` (es de cada máquina) ni `custom/scripts/__restore_video_wallpaper.sh` (lo genera `switchwall.sh`, y lo hace con un `mv` encima, que sustituye el enlace de stow en cada cambio de fondo) |
| `illogical-impulse/` | `config.json` del shell (barra, dock, sidebars, temas) |
| `quickshell/` | Archivos **enteros** del shell de end-4, con sus hashes en `MANIFEST`. No son enlaces de stow: los copia `install.py` |
| `patches/` | Legado de la v14, cuando esto eran diffs. Ya no lo usa nada — se puede borrar |
| `alacritty/` | Terminal |
| `bin/` | Scripts propios: `recorder` (grabación de pantalla), `reparar-pantallas` (recupera el DisplayPort cuando despierta sin EDID), `casco-bateria` (dice la carga del G733 al pulsar su botón) y `barra-viva` (vuelve a levantar la barra si quickshell se cae) |
| `linux-wallpaperengine/` | Parche para que el fondo animado (`bin/.local/bin/fondo-animado`) muestre la canción, y cómo compilarlo. No es de stow |
| `fish/` | Shell |
| `fastfetch/` | Resumen del sistema al abrir la terminal |
| `starship/` | Prompt |
| `system/` | Archivos de `/etc` y `/usr/share`, los instala `install.py` |
| `wallpaper/` | Fondo actual — de él sale la paleta Material You |

## Instalación en una máquina nueva

```bash
# 1. Primero end-4, que es la base
bash <(curl -s https://ii.clsty.link/get)

# 2. Luego esto, que va encima
git clone https://github.com/MARCROCK22/dotfiles.git ~/dotfiles
cd ~/dotfiles
sudo pacman -S --needed - < pkglist.txt
python3 install.py
```

`install.py` es interactivo: enlaza con **stow** los paquetes de configuración,
copia los archivos del shell comprobando sus hashes contra `quickshell/MANIFEST`,
instala los archivos de sistema con sudo y **configura los monitores** leyendo
`hyprctl monitors all -j`.

> Si vas a instalar en un equipo nuevo, lee primero **[MIGRACION-PC.md](MIGRACION-PC.md)**.
> Cubre el dual boot con Windows, los ajustes de BIOS y las diferencias de
> hardware.

## Configuración de pantallas

La hace `install.py`. Detecta las pantallas conectadas y escribe
`~/.config/hypr/monitors.lua`, que `hyprland.lua` de end-4 carga **después** de
`custom/` — así que gana sobre cualquier otra cosa.

```bash
python3 install.py --solo-monitores
```

Pregunta modo, escala y posición por cada pantalla, ofreciendo los modos reales
que reporta el driver. Soporta varios monitores: `hl.monitor()` es acumulativo,
una llamada por pantalla.

## Lo que hay que revisar a mano

**Los archivos del shell, en `quickshell/`.** Son copias **enteras** de archivos
de end-4, no diffs. `quickshell/MANIFEST` lleva una línea por archivo con su
sha256 y su tipo:

- **`reemplazo`** — el archivo existe en end-4 y lo pisamos.
- **`nuevo`** — no existe en end-4, es aportación propia. Copiarlo no puede
  romper nada de end-4.

`install.py` compara los hashes antes de copiar y avisa si alguno no cuadra.

El precio de guardar archivos enteros en vez de diffs es que un `reemplazo`
**pisa en silencio** lo que end-4 haya cambiado en esa versión. Por eso, tras
cada actualización de end-4, hay que mirar los cuatro `reemplazo` uno por uno.
Para actualizar la copia del repo desde la máquina origen, sin pasar por stow:

```bash
python3 install.py --solo-shell
```

El ciclo completo tras cada actualización está en **[MANTENIMIENTO.md](MANTENIMIENTO.md)**.

| Archivo (`reemplazo`) | Por qué está modificado |
|---|---|
| `bar/BarContent.qml` | Diseño propio sobre banda sólida de borde a borde, copiado de una referencia. Izquierda: píldora del reloj, puntos de workspace sueltos, botón de overview y ventana enfocada sin píldora. Centro vacío. Derecha sin islas: recursos, bandeja e indicadores separados por barras `/` |
| `common/Config.qml` | Añade al esquema los ajustes de los widgets propios (`alertLine`, `dgpu`, `pulse`, `quickControls`, `media.showArtist`…). Solo suma, no quita nada de end-4 |
| `bar/Media.qml` | Cinco cambios. Entre ellos: el icono de la app que suena en vez del glifo de pausa, y poder fijar qué reproductor muestra. Los demás: **Cero**: se puede fijar qué reproductor muestra, para clavar el del centro a Spotify. **Cero**: con nada sonando pone «Nada reproduciendo» en vez de quedarse clavado en lo último. **Uno**: el artista detrás del título pasa a colgar de `bar.media.showArtist`. **Dos**, y es un bug de end-4: el texto tenía un `width:` explícito dentro de un Layout que restaba `CircularProgress.size`, una referencia estática que no resuelve; daba NaN y `elide` no recortaba, así que al apretar la isla el texto se dibujaba encima de los anillos |
| `bar/StyledPopup.qml` | **Bug de end-4**: `margins.left` no se acota a la pantalla, los popups se recortan cerca de un borde |
| `background/Background.qml` | **Bug de scrolloverview**: el plugin solo dibuja `LAYER_BACKGROUND` y end-4 pinta en `WlrLayer.Bottom`, así que el overview salía gris |

Los dos últimos son **bugs ajenos**, no personalización. Si se arreglan aguas
arriba, esos dos archivos salen del repo.

**El plugin del overview.** No es un paquete de pacman:

```bash
hyprpm add https://github.com/yayuuu/hyprland-scroll-overview.git
hyprpm update && hyprpm enable scrolloverview
```

La ruta del `.so` en `custom/general.lua` lleva el nombre de usuario dentro
(`/var/cache/hyprpm/<usuario>/...`). **`install.py` lo detecta y ofrece
corregirlo** si la ruta no existe.

Y recuerda: **cada `hyprpm update` recompila el `.so`**, y tras cada
actualización de Hyprland hay que repetirlo o el plugin deja de cargar.

## Notas

- **Hyprland 0.55+ usa Lua**, no hyprlang. `hyprctl keyword` falla con
  *"can't work with non-legacy parsers"*; para probar en caliente, `hyprctl eval`.
- **`custom/` gana sobre `hyprland/`**: se carga después. Nunca editar
  `~/.config/hypr/hyprland/`, lo pisa cada actualización de end-4.
- **Los plugins de hyprpm se compilan contra la versión exacta de Hyprland.**
  Tras cada actualización del compositor hay que volver a lanzar `hyprpm update`
  o el plugin deja de cargar. **Y `hyprpm update` a secas NO siempre basta**:
  decide si bajar cabeceras nuevas mirando el número de versión de Hyprland, así
  que cuando solo cambia el número de compilación del paquete (`0.56.2-1` →
  `0.56.2-2.1`, que trajo aquamarine 0.14 → 0.15) dice *"Headers up to date"*,
  recompila contra cabeceras rancias y el plugin sigue sin cargar. Peor aún:
  *anota* el hash nuevo en `state.toml` mientras compila con el viejo, así que
  el estado miente y hay que ir a mirar la fecha de `headersRoot/`. La salida es
  `hyprpm update -f`, que se salta la comprobación y clona las fuentes de
  verdad. Síntoma: cartel rojo de *unknown config key 'plugin.X.*'* al arrancar,
  y `hyprctl plugin load` respondiendo *"Version mismatch"*. Para comparar,
  `hyprctl systeminfo` imprime el ABI del compositor vivo y
  `/var/cache/hyprpm/<usuario>/state.toml` el del plugin.
- **Nvidia**: `system/nvidia/` limita la fuga de VRAM del driver (~1 GiB en vez
  de ~100 MiB). Solo importa cuando el compositor corre **sobre** la Nvidia; en
  modo híbrido, con la sesión en la Intel, no interviene.
- **`prime-run`**: en portátiles con gráficos híbridos, los juegos necesitan
  `prime-run %command%` en las opciones de lanzamiento de Steam.
- **quickshell se cae solo al cerrar ventanas.** Pide una captura de una ventana
  que ya se cerró; eso en Wayland es un error de protocolo y Hyprland expulsa al
  cliente. No deja volcado, así que no aparece en `coredumpctl`. Lo dispara el
  overview (es lo único que retrata ventanas en vivo con el dock apagado) y
  Sober/Roblox es quien mejor lo provoca, porque al cerrar la ventana el proceso
  revienta ([sober#1867](https://github.com/vinegarhq/sober/issues/1867)).
  La carrera está en el código compilado de quickshell, no en el QML: **desde la
  configuración no hay parche**. De ahí `barra-viva`. La 0.3.1 arregla varias
  cosas del ciclo de vida de las ventanas y podría valer, pero end-4 clava el
  commit a mano (`illogical-impulse-quickshell-git` = *"pinned commit"*), así
  que actualizar significa saltarse el clavo y arriesgar la configuración.

## Migración al PC de escritorio (dual boot con Windows)

Tres cosas que hay que hacer **antes** de instalar, en este orden.

**1. Reducir la partición desde Windows.** Usar el Administrador de discos de
Windows, no el instalador de Linux. Dejar el hueco sin formatear y que CachyOS
lo use.

**2. Desactivar el Inicio rápido de Windows.** Panel de control → Opciones de
energía → Comportamiento de los botones de inicio/apagado. Sin esto Windows
deja el disco en hibernación, y Linux lo monta en solo lectura o lo corrompe.
En dual boot no es opcional.

**3. Poner el reloj del hardware en UTC.** Windows asume hora local y Linux
asume UTC; sin arreglarlo la hora se desfasa varias horas cada vez que se
cambia de sistema. En PowerShell como administrador:

```powershell
reg add "HKLM\SYSTEM\CurrentControlSet\Control\TimeZoneInformation" /v RealTimeIsUniversal /t REG_DWORD /d 1 /f
```

### Arranque

- CachyOS usa **limine**, no GRUB. Los tutoriales de dual boot que se
  encuentran por ahí hablan de GRUB y no aplican directamente.
- En ASUS: `Esc` para el menú de arranque, `F2` para la BIOS. Secure Boot solo
  se puede desactivar **después** de establecer una contraseña de
  administrador; hasta entonces la opción aparece en gris.

### Diferencias de hardware entre los dos equipos

|  | Laptop (ASUS TUF) | PC de escritorio |
|---|---|---|
| GPU | Intel Iris Xe + RTX 3050 | RTX 4060 sola |
| Compositor corre en | la Intel | la Nvidia, siempre |
| `prime-run` | necesario para juegos | no aplica |
| `supergfxctl` | gestiona el cambio | no aplica |
| Perfil de VRAM | necesario | **también necesario** |

En el PC no hay gráficos híbridos, así que todo pasa por el driver de Nvidia
desde el arranque. Verificar `nvidia_drm.modeset=1` y usar driver 555 o
superior, que es donde llegó *explicit sync*.
