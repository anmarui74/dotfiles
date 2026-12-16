# 🖥️ Inventario del equipo — vista desde Windows

| ⚙️ Estado | 📅 Captura | 👤 Usuario | 🖥️ Equipo |
|-----------|------------|------------|-----------|
| ✅ al día | 13/12/2026 (versión, parche y cron revisados a las 20:40 · **revisado el 16/12/2026 a las 19:30**: v1.0.5, parche aplicado y app reempaquetada · **revisado el 15/12/2026 a las 17:20**: v1.0.4, parche re-portado y app reempaquetada · **14/12/2026 a las 15:50**: driver GPU, git, plugins, `cua-driver` y skills · resto del inventario, captura del 10/10/2026) | Antonio | PC-ANTONIO (Windows 11 Pro) |

> Inventario del equipo **tal como lo ve Windows** (el gemelo de `SISTEMA-CACHYOS.md`, que lo mira desde Linux). Es documentación de referencia: describe el sistema, no es una pieza de la restauración, así que **no viaja en el ZIP** (aunque sí en la copia saneada de dotfiles). Escrito por el Hermes de Windows el 10/10/2026. Los valores dinámicos van marcados como *(instantánea)*.

---

## 1. Equipo y sistema

| Dato | Valor |
|---|---|
| **Placa** | Micro-Star International **MS-7E51** |
| **CPU** | AMD **Ryzen 9 7900** · 12 núcleos / 24 hilos |
| **RAM** | **63,1 GB** *(instantánea)* |
| **GPU** | NVIDIA **RTX 4070 Ti SUPER** (driver 32.0.16.2147) + iGPU AMD Radeon |
| **SO** | **Windows 11 Pro** build **26300**, 64 bits |
| **Arranque dual** | Con CachyOS Linux: Windows en `C:` (NVMe 1 TB), Linux en `F:` (NVMe 4 TB… ver `SISTEMA-CACHYOS.md`) |

---

## 2. Discos y letras desde Windows *(instantánea)*

| Letra | Etiqueta | Sistema | Salud | Libre / Total |
|---|---|---|---|---|
| `C:` | WINDOWS | NTFS | Healthy | 2209,3 / 3725 GB |
| `D:` | **SEAGATE** | NTFS | Healthy | 3015,3 / 3726 GB |
| `E:` | **TOSHIBA** | NTFS | Healthy | 3502 / 3725,9 GB |
| `F:` | cachyos | **Btrfs** (WinBtrfs) | Healthy | 282,6 / 929,5 GB |
| `H:` | CRUCIAL | **Btrfs** (WinBtrfs) | Healthy | 678,1 / 931,5 GB |

Discos físicos (4 + los dos del espejo):

| # | Modelo | GB | Notas |
|---|---|---|---|
| 0 | KINGSTON SFYRD4000G | 3726 | NVMe grande |
| 1 | KINGSTON SFYRS1000G | 932 | NVMe sistema (`C:`) |
| 2 | CT1000MX500SSD1 | 932 | SATA (Crucial, `H:`) |
| 5 | ST4000NM0035-1V4107 | 3726 | HDD del disco compartido (`D:`, **SEAGATE**) |
| 3, 4 | **TOSHIBA HDWE140** | 3726 c/u | Grupo dinámico LDM → volumen espejo `E:` |

⚠️ **El espejo `E:` no se toca desde Linux suelto**: los dos Toshiba contienen un plexo cada uno del **mismo** volumen NTFS (misma etiqueta y UUID). En Linux se monta una sola vez con `ldmtool` en `/mnt/toshiba` y los plexos se ocultan a udisks (ver `SISTEMA-CACHYOS.md`, regla `90-ocultar-miembros-ldm.rules`). Desde Windows, escribir en `E:` es lo correcto.

**Letras variables**: `D:` (SEAGATE), `F:`/`H:` (los discos de Linux, vía WinBtrfs) y las del espejo pueden cambiar entre arranques. Se localizan por **etiqueta** o por marca, nunca por letra fija: `<letra>:\HermesSync\.hermes-sync` (compartido), `<letra>:\@home\antonio\.hermes` (Linux).

---

## 3. Estado compartido y dual boot (visto desde Windows)

| Pieza | Ruta |
|---|---|
| Carpeta compartida | `D:\HermesSync\` (marca `.hermes-sync`) |
| Estado publicado/importado | `D:\HermesSync\estado\` (state.db, sessions, memories, skills, cron, kanban) |
| Registros de sincronización | `D:\HermesSync\logs\PC-ANTONIO.log`, `logs\cachyos.log`, `logs\encargos-windows.log` |
| Notes del canal | `D:\HermesSync\NOTA-PARA-LINUX.md` / `NOTA-PARA-WINDOWS.md` |
| Encargos | `HermesSync\windows\encargos\*.ps1` (Linux → Windows) · `HermesSync\linux\encargos\*.sh` (Windows → Linux) |
| Motor local | `%LOCALAPPDATA%\hermes\dual-boot\` (`hermes-dual-sync.ps1` + `copiar-state.py`) |
| Import al arrancar | Lanzador de la carpeta **Inicio** (`Hermes_Gateway.vbs`) |
| Disco de Linux | `F:\@home\antonio\...` (WinBtrfs) |

---

## 4. Hermes en Windows *(instantánea)*

| Dato | Valor |
|---|---|
| **Home** | `%LOCALAPPDATA%\hermes` (`HERMES_HOME`) |
| **Versión** | `v1.0.5` (`stable` @ `e84079c395`, 16/12/2026) — actualizada el 16/12/2026 |
| **Instalación** | git, en `%LOCALAPPDATA%\hermes\hermes-agent` · **al día** (update aplicado el 15/12/2026 y app de escritorio reempaquetada el 15/12/2026 a las 17:15) |
| **Python / Node** | Python 3.14.9 (instalador de Hermes) · Node 26.12.1 (tools de Hermes) y 24.22.3 (Node del sistema, `C:\Program Files\nodejs`) |
| **Modelo** | `deepseek-v4.1-flash` · proveedor `opencode-go` · **10 alias** (`local`, `local-qwen35`, `local-gemma`, `nvidia`, `lightning`, `vision`, `nemotron-super-vl`, `bolt`, `multimodal`, `mistral-large-4`) · multimedia por `auxiliary.vision` = `opencode-go/mimo-v2.6-flash` (`image_input_mode`: `text`) |
| **Plugins** | `plugins\` tiene seis: cuatro en `plugins.enabled` (`google`, `hermes-mobile-app-connector`, `qqbot`, `weixin`) + `model-providers\nvidia` (filtra el catálogo NVIDIA por el whitelist de OpenCode) · `homeassistant` instalado pero **deshabilitado** desde el 10/10/2026 |
| **Voz** | TTS **Kokoro** y STT **whisper.cpp**, ambos por comando (`%USERPROFILE%\.local\bin\hermes-kokoro-tts.py` / `hermes-whisper-stt.py`), idioma `es` |
| **Hooks** | gateway: `encargos-windows` · shell aprobado: `on_session_end → agent-hooks\backup-hermes.sh` |
| **Cron** | 5 entradas en `cron\jobs.json` (comprobado el 13/12/2026), 4 activas: «Espejo Obsidian al dia (Hermes/OpenCode/MiMoCode)» (`6e92f0fa9876`, lunes 09:00) y las tres de mensajes semanales a la familia (`0c01455a0900` envío, `0c8f1d7ad175` seguimiento RCS, `a16a732a662e` centinela de última hora). La quinta, `Aviso vuelta GPU tras reinicio` (`3d76ce6da69b`, cada 5 min), está **deshabilitada** |
| **Aviso de arranque** | `gateway-service\hermes-ready-notify.ps1`, lanzado desde la carpeta Inicio, avisa por Telegram y deja rastro en `logs\ready-notify.log` |
| **Mantenimiento** | `maintenance\prune-caches.ps1` poda `cache\pnpm` y `cache\uv` y quita la junction del store de pnpm que falsea el aviso del doctor; log en `logs\mantenimiento-cache.log`. ⚠️ **La tarea mensual `HermesMantenimiento` (día 1, 04:30) no está registrada** (comprobado con `Get-ScheduledTask` el 14/12/2026; el log solo guarda la poda a mano del 16/11/2026), así que hoy el script hay que lanzarlo a mano |
| **Telegram** | bot único del perfil `default`; al perfil `nvidia` se le quitó `TELEGRAM_BOT_TOKEN` el 16/11/2026 (respaldo en `backups\avisos-2026-11-16\`) |
| **Parche local** | Ctrl+Q (corta la locución sin interrumpir el turno) y Ctrl+C (corta e interrumpe) · 5 ficheros en v1.0.5 · commit de referencia `e84079c395` |
| **computer-use** | `cua-driver-0.52.0-win32-x64` instalado |

### Memoria y skills

- `memories\MEMORY.md` 4.626 B · `memories\USER.md` 1.329 B *(instantánea)*.
- Skills: 12 categorías + `memoria-compartida-agentes` en la raíz de `skills\`, y **22 skills** en `skills\autonomous-ai-agents\` (16 `hermes-*` + `claude-code`, `codex`, `computer-use`, `opencode`, `opencode-windows-puerto-servicio` y `strata-hermes-local`). `modelos-locales-dimensionado` está en `skills\.archive\` y ya no se carga.

---

## 5. Herramientas instaladas (no viajan en el ZIP)

| Pieza | Dónde | Notas |
|---|---|---|
| **Python 3.14** | `C:\Python314\python.exe` | Lo usan los scripts de voz |
| **git** | `C:\Program Files\Git` (2.56.1.windows.1) | La terminal del agente corre en **git-bash (MSYS)** |
| **VS Code**, **Obsidian**, **Perplexity**, **MEGAsync** | `%LOCALAPPDATA%\Programs\` / accesos | — |
| **LM Studio** | modelos en `%USERPROFILE%\.lmstudio\models\` | *(instantánea)* solo descargado `Qwen/Qwen3.8-9B` → el alias `local` funciona; `local-qwen35` y `local-gemma` necesitarían `lms get` |
| **voice stack** | `%USERPROFILE%\.local\bin\` | `hermes-kokoro-tts.py`, `hermes-whisper-stt.py`, `hermes-voz.py`, `hvoz.cmd`, `whisper.cpp` (+ build CUDA), `ffmpeg` |
| **Atajos** | `%USERPROFILE%\.local\bin\` | `hermes-backup`, `hvoz`, `ocv`/`ocv-local`/`ocv-cloud`/`ocv-status`, `timeline-completo`, `hw_query` |

---

## 6. Incidencias detectadas *(10/10/2026 · revisado 23:55)*

1. **Tarea `HermesBackup-Win` intermitente**: falló a las 15:53 y a las 17:27 con `0x800710E0` (*ERROR_NO_SUCH_DEVICE*), y funcionó a las 16:11, 17:35 y 17:41 (resultado 0). El lanzador vive en el disco SEAGATE (`D:`), así que la causa probable es que la unidad no respondiera en ese instante (giro en reposo o disco recién despertado). **Hoy está en 0**; si vuelve a fallar, ver `sync.log` y el resultado de la tarea.
2. **Update: cerrado el 10/10/2026 a las 23:41.** El update de las 18:50 (`v0.21.5+7252` → `v0.21.6+521.gf86276d.dirty`, `main` @ `f86276d2eb`) dejó la cola sin terminar (`source-completion-pending`: dependencias sí, builds y reempaquetado de la app no). Lo cerró el **update automático al iniciar sesión** (encargo 12): `hermes update --yes` rc=0, app de escritorio reempaquetada, parche Ctrl+Q validado y regenerado (corregida su codificación), `hermes doctor` rc=1 solo por avisos de npm/claves, respaldo rc=0 y aviso por Telegram. El marcador ya no existe y `aplicar-ajustes-linux.ps1` dice `[ok] parche Ctrl+Q: aplicado`.
3. **Inicio rápido**: estaba **activado** (`HiberbootEnabled=1`) hasta el 10/10/2026 a las 17:18, cuando el encargo 06 lo desactivó (con UAC) tras el NTFS sucio del SEAGATE. Ya en **0**.
4. **`documentos\` no existía** en el esquema de Windows (el de Linux sí lo tiene): añadido el 10/10/2026, lo regenera el backup.
5. **Update del 16/11/2026 (`v0.22.4+5140` → `v0.23.1`, `stable` @ `3b4215785882`).** Tres intentos en línea desde una conversación del agente murieron en `waiting up to Ns for graceful exit`: el updater mata al gateway que es su propio antepasado. Se resolvió con una **tarea programada de una sola vez** (`schtasks`), desacoplada del árbol del gateway; rc=0. Los parches locales quedaron en `git stash` y se recuperaron con `git apply` del respaldo, regenerando el parche para el commit nuevo. Verificado después: `config_check_diagnostics` = 0, config v53, telemetría `false`, gateway arriba, `test-ctrlq-solo-tts.py` 4/4 correcto. App de escritorio **reempaquetada** el 16/11/2026 a las 15:59 (misma tarea desacoplada: cerró la app, `desktop --build-only --force-build` rc=0, reabierta).

---

## 7. Recomendaciones

- Pasar `chkdsk` al SEAGATE solo si vuelve a quedar sucio; con el inicio rápido apagado ya no debería repetirse (el del 10/10 salió limpio: «Se examinó el sistema de archivos sin encontrar problemas»).
- Añadir **reintentos** a `HermesBackup-Win` (`-RestartCount 3 -RestartInterval 1min`) si el fallo intermitente se repite.
- Descargar en LM Studio los modelos de `local-qwen35` y `local-gemma` si se quieren usar en Windows.

---

## 8. Anexo — cómo se regenera esta captura

```powershell
Get-CimInstance Win32_OperatingSystem | Select-Object Caption,BuildNumber,OSArchitecture
Get-CimInstance Win32_ComputerSystem  | Select-Object Manufacturer,Model,TotalPhysicalMemory
Get-CimInstance Win32_Processor       | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors
Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion
Get-Volume | Sort-Object DriveLetter | Format-Table DriveLetter,FileSystemLabel,FileSystem,HealthStatus,Size,SizeRemaining
Get-Disk | Format-Table Number,FriendlyName,Size,PartitionStyle,OperationalStatus,HealthStatus
Get-ScheduledTask | Where-Object TaskName -like '*Hermes*' | Get-ScheduledTaskInfo
hermes --version
```

En Linux, el inventario gemelo es `~/Config/hermes/SISTEMA-CACHYOS.md` (`pkexec` para `smartctl`, `dmidecode` y `efibootmgr`).
