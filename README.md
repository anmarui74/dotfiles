# dotfiles

Copia de la configuración de Antonio en CachyOS (Arch) y Windows.
Índice revisado el **01/12/2026**: 32 carpetas, 7.022 ficheros versionados.

## Resumen

| Categoría                           | Carpetas | Contenido                                            |
| ----------------------------------- | -------- | ---------------------------------------------------- |
| Terminales                          | 2        | alacritty, kitty                                     |
| Shells                              | 2        | bash, zsh                                            |
| Gestores de ventanas X11            | 5        | bspwm, bspwm arcolinux, i3, qtile, sxhkd             |
| Wayland                             | 2        | hypr, waybar                                         |
| Barras, lanzadores y notificaciones | 5        | polybar, rofi, jgmenu, dunst, picom                  |
| Editores                            | 2        | neovim, Nano                                         |
| Utilidades de escritorio            | 4        | conky, neofetch, kde, zipewader                      |
| Exploradores y sincronización       | 2        | ranger, rclone                                       |
| Agentes de IA                       | 5        | hermes, hermes-win, opencode, opencode-win, mimocode |
| Scripts y herramientas propias      | 3        | shell, scripts, utilidades rust                      |

## Terminales

| Carpeta     | Contenido                    | Funcionalidad                                                                                             |
| ----------- | ---------------------------- | --------------------------------------------------------------------------------------------------------- |
| `alacritty` | `alacritty.yml` (930 líneas) | Config del emulador Alacritty con el esquema de color «3024 (dark)», fuente, ventana y atajos de teclado. |
| `kitty`     | `kitty.conf`                 | Terminal por defecto: DroidSansMono Nerd Font 12, sin decoraciones, caja de 820×1060 con 5 px de relleno. |

## Shells

| Carpeta | Contenido                                                | Funcionalidad                                                                                 |
| ------- | -------------------------------------------------------- | --------------------------------------------------------------------------------------------- |
| `bash`  | `antonio/.bashrc`, `root/.bashrc`, `themes/antonio/`     | Configuración de oh-my-bash con tema propio `antonio` (incluye copia de seguridad del tema).  |
| `zsh`   | `antonio/.zshrc`, `root/.zshrc`, `themes/` (3 variantes) | Configuración de oh-my-zsh con `ZSH_THEME="antonio_2"` y tres versiones del tema para elegir. |

## Gestores de ventanas X11

| Carpeta           | Contenido                                     | Funcionalidad                                                                                                                                                                              |
| ----------------- | --------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `bspwm`           | `bspwmrc` (57 líneas)                         | Arranque mínimo de bspwm: sxhkd, picom, nitrogen, applets de bandeja y `xrandr` para el monitor vertical + principal.                                                                      |
| `bspwm arcolinux` | bspwm + polybar + picom + sxhkd (23 ficheros) | Despliegue completo heredado de ArcoLinux: `autostart.sh`, scripts de reglas externas y pseudo-tiling, `picom-toggle`, `sxhkdrc` de 606 líneas, polybar con 9 scripts y fondo de pantalla. |
| `i3`              | `i3/config` + `i3blocks/`                     | Configuración de i3 con barra i3blocks: CPU (C y binario), memoria, volumen, batería en Python, Spotify, actualizaciones de pacman y teclas de bloqueo.                                    |
| `qtile`           | `config.py`, `autostart.sh`                   | WM escrito en Python: distribución de teclado española, `xrandr` de dos monitores, udiskie, nm-applet, Dropbox y MEGAsync.                                                                 |
| `sxhkd`           | `sxhkdrc`                                     | Atajos globales independientes del WM: kitty, rofi (drun/run/window), menú de apagado y capturas.                                                                                          |

## Wayland

| Carpeta  | Contenido                                                         | Funcionalidad                                                                                                                             |
| -------- | ----------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| `hypr`   | `hyprland.conf`, `hypridle.conf`, `hyprpaper.conf`, `megasync.sh` | Hyprland con dos monitores 2560×1440 (uno girado), 8 espacios de trabajo repartidos, autostarts y fondo de pantalla.                      |
| `waybar` | `config`, `style.css`, `power_menu.xml`                           | Barra de estado para Hyprland: CPU, temperatura, memoria, disco, workspaces, bandeja, bluetooth, red, audio y reloj, con menú de energía. |

## Barras, lanzadores y notificaciones (X11)

| Carpeta   | Contenido                                                | Funcionalidad                                                                                                                                                   |
| --------- | -------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `polybar` | `config`, `config_zatiel`, `launch.sh`, `scripts/`       | Barra principal con módulos propios: Spotify (estado y scroll), actualizaciones de Arch y AUR, temperatura por núcleos, volumen PulseAudio, IP pública y meteo. |
| `rofi`    | `config.rasi`, `themes/`, `powermenu/`, `mpd/`, `run.sh` | Lanzador en español con iconos del tema Paper, temas catppuccin/onedark, menú de apagado con confirmación y control de MPD.                                     |
| `jgmenu`  | `jgmenurc`, `prepend.csv`, `backup/`                     | Menú de escritorio en rejilla de 3 columnas (1000×610) con entradas propias; conserva seis backups de 2023.                                                     |
| `dunst`   | `dunstrc` (462 líneas) + `.back`                         | Servidor de notificaciones: posición, geometría y colores de los avisos del escritorio.                                                                         |
| `picom`   | `picom.conf`                                             | Compositor de X11: animaciones de 300 ms, esquinas redondeadas de 10 px y exclusiones por clase de ventana.                                                     |

## Editores

| Carpeta  | Contenido                                           | Funcionalidad                                                                                                                                                                                                                                     |
| -------- | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `neovim` | `nvim-lua/`, `nvim-nv/`, `.vimrc`, `DroidSansMono/` | Tres configuraciones: Neovim en Lua con lazy.nvim (airline, lualine, cmp + luasnip, LSP, mason, devicons, colorizer), Neovim en Vimscript con corrector ortográfico español y un `.vimrc` clásico; incluye las fuentes Nerd Font Droid Sans Mono. |
| `Nano`   | `.nanorc`                                           | Fichero de arranque de nano con todas las opciones documentadas y comentadas.                                                                                                                                                                     |

## Utilidades de escritorio

| Carpeta     | Contenido                                         | Funcionalidad                                                                                                                                                                |
| ----------- | ------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `conky`     | `Antonio/` (Gotham, seamod, anillos Lua)          | Dos widgets de escritorio: Gotham y seamod con anillos dibujados en Lua (`conky_lunatico.lua`, `seamod_rings.lua`), más la fuente ConkySymbols y capturas de referencia.     |
| `neofetch`  | `config.conf` (893 líneas) + `.bak`               | Salida personalizada de neofetch: bloque de hardware del ASUS Z170 PRO GAMING (CPU, memoria, GPU, resolución) y bloque de WM/tema/iconos.                                    |
| `kde`       | `dolphin root/`                                   | Nota y `.desktop` ya editado para abrir Dolphin (y Kate) como root con `pkexec env …` sin lanzar todo KDE como superusuario.                                                 |
| `zipewader` | `extension.js`, `prefs.js`, `schemas/`, `.tar.gz` | Extensión propia de GNOME Shell «Zipe Weather»: tiempo actual y pronóstico de 10 días en la barra superior con la API de Open-Meteo (sin clave), compatible con GNOME 45–51. |

## Exploradores y sincronización

| Carpeta  | Contenido                                                                | Funcionalidad                                                                                                                                                                             |
| -------- | ------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ranger` | `rc.conf`, `rifle.conf`, `commands.py`, `scope.sh`, `plugins/devicons2/` | Explorador de ficheros en terminal, con aperturas por tipo, previsualizaciones y el plugin de iconos devicons2.                                                                           |
| `rclone` | `setup-rclone.sh`, `backup-rclone-weekly.sh`, `rclone.conf`, `README.md` | Montaje de Google Drive en Arch: instalación de rclone + fuse3, remote `gdrive` con client ID propio y copia semanal de la configuración. El `rclone.conf` versionado es plantilla vacía. |

## Agentes de IA

| Carpeta        | Contenido                                                                                           | Funcionalidad                                                                                                                                                                                                                                                                            |
| -------------- | --------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `hermes`       | 300 ficheros: `AGENTS.md`, `SOUL.md`, `config.yaml`, `scripts/`, `units/`, `dual-boot/`, `parches/` | Copia saneada del perfil de Hermes Agent en Linux: reglas del agente, configuración, backup/restauración, sincronización del dual boot (`hermes-dual-sync.sh`), espejo del vault de Obsidian, auditoría, unidades y timers de systemd, parches del TUI (Ctrl+Q) y despliegue en Windows. |
| `hermes-win`   | 73 ficheros en PowerShell                                                                           | Equivalente de Windows: `AGENTS-WIN.md`, `SISTEMA-WINDOWS.md`, backup completo, `check-setup-win`, restauración, registro de tareas programadas, avisos de arranque y cierre del gateway, vigía de GPU y voz (Kokoro/Whisper).                                                           |
| `opencode`     | 540 ficheros: `AGENTS.md`, `documentacion/`, `sesion-opencode/`, `data/`                            | Configuración saneada de OpenCode en Linux: perfiles JSON, ocho manuales (Ollama, LM Studio, voz, recuperación), mod de voz propia, integración con Dropbox y OnlyOffice, scripts de backup y sincronización.                                                                            |
| `opencode-win` | 74 ficheros                                                                                         | Lo mismo para Windows: `cli.json`, perfiles cloud/local, lanzadores `.cmd`, voz con Kokoro y Whisper en PowerShell, plugin de barra lateral y scripts de verificación.                                                                                                                   |
| `mimocode`     | 36 ficheros: `AGENTS.md`, `documentacion/`, `sesion-mimocode/`                                      | Configuración de MiMoCode para Linux: siete manuales, `mimocode.jsonc` saneado, mod de voz (STT/TTS en JS), proxy de LM Studio y comprobador de la lista blanca de NVIDIA.                                                                                                               |

## Scripts y herramientas propias

| Carpeta           | Contenido                                                     | Funcionalidad                                                                                                                                                                                                      |
| ----------------- | ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `shell`           | `gestor_paquetes_arch.sh`                                     | Menú de mantenimiento de Arch (`update`, `install`, `clean`, `full`) que detecta yay, paru o pacman y colorea la salida.                                                                                           |
| `scripts`         | `pre-commit-secretos.sh`                                      | Hook de git que aborta el commit si lo preparado contiene tokens de Google, GitHub o Slack; nace del rechazo de un push el 01/12/2026.                                                                             |
| `utilidades rust` | `arcman`, `arcman-gui`, `backup-rs`, `clean`, `display-cycle` | Cinco programas en Rust: gestor de paquetes en CLI y en GUI (Iced), backup con espejo y snapshots por hardlinks, limpiador de huérfanos y caché de pacman, y selector visual de pantallas estilo Win+P para GNOME. |

## Notas

- **Backups con fecha** dentro de algunas carpetas (`.bak`, `.back`, `(copia)`, `AGENTS.md.bak-*`): 31 en `hermes`, 7 en `hermes-win` y sueltos en `bash`, `dunst`, `i3`, `neofetch`, `neovim` y `qtile`. Ninguno se carga en producción; son el histórico de cambios.
- **`hermes` y `hermes-win` están duplicados internamente** (`sesion-hermes/` repite la raíz). Ocupa el doble sin aportar nada; se puede podar cuando interese.
- **`utilidades rust` pesa 2,1 GB**, casi todo `target/` (artefactos de compilación) ya versionado: 5.777 de los 7.022 ficheros del repo. Es lo que hincha `.git` hasta 632 MB; candidato claro a `.gitignore` + `git rm -r --cached`.
- **Credenciales**: el `.gitignore` bloquea `*.env`, `auth.json`, `service.json`, tokens de rclone y secretos OAuth de Google; `scripts/pre-commit-secretos.sh` es la segunda barrera.
