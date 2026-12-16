# 🔄 Esquema de backup de Hermes Agent en Windows (equivalente al de Linux)

| ⚙️ Estado | 📅 Fecha | 👤 Usuario | 🖥️ Equipo |
|-----------|----------|------------|-----------|
| ✅ activo · rev. 14/12/2026 | 29/09/2026 | Antonio | PC-ANTONIO (Windows 11) |

> Réplica en Windows del esquema de `~/Config/hermes/` de Linux: respaldo canónico, ZIP con `restore-win.cmd` dentro, credenciales con permisos restringidos, retención de 30 días y copia saneada (sin claves) en dotfiles. Origen: `D:\HermesSync\PARA-WINDOWS-backup.md`. ⚠️ En Windows hay **dos paquetes de respaldo activos**; ver «Respaldo rápido» al final del apartado Procedimientos para no confundirlos.

---

## 📑 Índice
1. [Estructura](#estructura)
2. [Qué se respalda y qué no](#qué-se-respalda-y-qué-no)
3. [Credenciales y claves de API](#credenciales-y-claves-de-api)
4. [Procedimientos](#procedimientos)
5. [Restauración](#restauración)
6. [Requisitos externos (lo que no viaja en el ZIP)](#requisitos-externos-lo-que-no-viaja-en-el-zip)
7. [Automatización (tareas programadas)](#automatización-tareas-programadas)
8. [Motor del dual boot en este equipo](#motor-del-dual-boot-en-este-equipo)
9. [Traspaso de información con Linux (canal de encargos)](#traspaso-de-información-con-linux-canal-de-encargos)
10. [Voz local (Kokoro TTS + whisper.cpp)](#voz-local-kokoro-tts--whispercpp)
11. [Modelos y alias](#modelos-y-alias)
12. [Parches locales del CLI (Ctrl+Q)](#parches-locales-del-cli-ctrlq)
13. [Herramientas propias y atajos](#herramientas-propias-y-atajos)
14. [Skills propias](#skills-propias)
15. [Inventario del equipo](#inventario-del-equipo-sistema-windowsmd)
16. [Documentación de configuración (documentos/)](#documentación-de-configuración-documentos)
17. [Reglas que NO se deben romper](#reglas-que-no-se-deben-romper)

---

## Estructura

- `%LOCALAPPDATA%\hermes` → configuración **ACTIVA** (la que usa Hermes; `HERMES_HOME`).
- `D:\Linux\Config\Hermes-Win\` → copia de **SEGURIDAD** para instalaciones desde limpio. La letra del disco SEAGATE la asigna Windows y **hoy es `D:`**; si algún día cambiara, se localiza por su marca: `<letra>:\HermesSync\.hermes-sync`.

```
D:\Linux\Config\Hermes-Win\
├── AGENTS-WIN.md            # este documento (reglas del esquema)
├── SISTEMA-WINDOWS.md       # inventario del equipo visto desde Windows (ver §15)
├── .gitignore               # se copia a dotfiles (si falta allí, el volcado lo borraría)
├── backup-hermes.ps1        # genera el ZIP + respaldo canónico + copia saneada
├── sync-hermes.ps1          # envoltorio de la tarea programada (cada 30 min)
├── check-setup-win.ps1      # verificación previa (aborta el backup si falla)
├── restaurar-hermes.ps1     # restauración desde el ZIP
├── bootstrap-hermes.ps1     # atajo al instalador desde limpio
├── instalar-desde-cero.ps1  # instalación completa en un equipo recién instalado (8 pasos)
├── registrar-tareas.ps1     # registra las tareas programadas y los lanzadores del Inicio
├── hermes-auditoria-manual.ps1  # auditoría del manual contra la configuración viva
├── verificar-voz-teclas.ps1   # tras cada update: Ctrl+C, Ctrl+Q y que un corte no repita el audio
├── vigilar-gpu.ps1          # vigía de GPU: registro de temperatura/potencia (§7)
├── commit-parche.txt        # commit de referencia del parche Ctrl+Q
├── hook-backup-hermes.sh    # copia del hook on_session_end (agent-hooks\backup-hermes.sh)
├── lanzar-oculto.vbs        # lanzador sin ventana de las tareas programadas
├── Hermes_VigilarGPU.vbs    # lanzador del vigía de GPU en la carpeta Inicio
├── backup-tarea.cmd         # envoltorio del .vbs para el Programador de tareas
├── documentos\              # copia de respaldo de los markdown de configuración (ver §16)
├── extras\bin\              # scripts propios de voz (hermes-kokoro-tts.py, hvoz, …)
├── parches\                 # parches históricos por commit (el vivo está en HermesSync\windows\parches)
├── backups\                 # zips hermes-win-backup-AAAAMMDD-HHMMSS.zip (ACL restringida)
├── sesion-hermes\           # respaldo canónico + instalador (config, .env, auth.json, SOUL, scripts\)
├── informe-instalacion-*.txt # informe que deja instalar-desde-cero.ps1 en cada ejecución
└── sync.log                 # histórico de sincronizaciones

D:\Linux\Documentos\dotfiles\hermes-win\   # copia SANEADA (sin claves), se versiona en git
```

Réplica en la home de Linux (partición btrfs de CachyOS vista con WinBtrfs; la letra cambia):

```
<F:>\@home\antonio\Config\Hermes-Win\                    # espejo del respaldo canónico (con credenciales)
<F:>\@home\antonio\Documentos\dotfiles\hermes-win\       # espejo de la copia saneada (repo git de dotfiles)
```

Nunca tocar `D:\Linux\Documentos\dotfiles\hermes\` (sin `hermes-win`): esa es la de Linux.

---

## Qué se respalda y qué no

| ✅ Dentro del ZIP | ❌ Fuera del ZIP |
|---|---|
| `config.yaml`, `SOUL.md`, `install_id`, `channel_directory.json`, `shell-hooks-allowlist.json` | `state.db*` y `sessions\` (histórico de conversaciones; viaja por el esquema dual boot) |
| `skills\`, `plugins\`, `memories\`, `scripts\`, `hooks\`, `agent-hooks\` | `cache\`, `logs\`, `runtime\`, `sandboxes\`, `terminal-sessions\` |
| `cron\` (sin `executions.db`) | `tools\`, `installs\`, `hermes-agent\` (clon git) |
| `kanban.db` (copia consistente con la API `.backup` de SQLite) | clones temporales, `pairing\`, `pending_messages\`, `state\` |
| `skins\`, `tui-widgets\`, `desktop-plugins\`, `pets\` (si existen) | ficheros `*.lock`, `*.pid`, `*.sock`, `__pycache__` |
| Credenciales: `.env`, `auth.json` y las de Google (`google_token.json`, `google_client_secret.json`, `gmail-app-password.txt`) en `credenciales\` (ACL restringida); `.env` y `auth.json` también en `sesion-hermes\` | `shared\` en dotfiles (sí va al ZIP: es el token del Portal Nous) |

`scripts\` es el código propio del perfil (puentes de los cronjobs y enviadores de correo): sin él, una restauración deja los trabajos programados sin programa que ejecutar. Va al ZIP y a `sesion-hermes\`.

El ZIP pesa unos pocos MB (frente a los ~3 GB del directorio completo).

---

## Credenciales y claves de API

- Las claves viven en `%LOCALAPPDATA%\hermes\.env` y los tokens OAuth en `auth.json`. Los de Google (token de Gmail, cliente OAuth y contraseña de aplicación del plan B) están sueltos en la raíz del perfil (`google_token.json`, `google_client_secret.json`, `gmail-app-password.txt`): el backup los mete en `credenciales\` y el saneado de dotfiles los deja fuera por estar en esa carpeta.
- **SÍ van** en el ZIP y en `sesion-hermes\`: son la copia de restauración. Por eso esas dos rutas llevan la herencia NTFS quitada y solo el usuario `anmarui74` con control total (`icacls <ruta> /inheritance:r /grant:r "USUARIO:(OI)(CI)F"`), equivalente al 0600/0700 de Linux.
- **NUNCA** deben estar en `D:\Linux\Documentos\dotfiles\`. Esa es la frontera real.
- Antes de dar por buena la copia saneada, `backup-hermes.ps1` ejecuta un escaneo en **dos fases**:
  1. Patrones (`nvapi-`, `oc_sk_`, `sk-…`, `AEMET_API_KEY=…`, `NVIDIA_API_KEY=…`, `OPENCODE_GO_API_KEY=…`, claves SSH, `BEGIN … PRIVATE KEY`, token de bot de Telegram).
  2. **Valores reales** extraídos de `.env` y `auth.json`, buscados literalmente en toda la copia (esta fase es la que encontró una clave escondida en Linux el 29/09/2026). Si algo aparece, el fichero se borra de la copia saneada y queda anotado en `AVISO-CLAVES-*.txt`.

---

## Procedimientos

### Backup manual
```powershell
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\Hermes-Win\backup-hermes.ps1
```
Antes de copiar nada ejecuta `check-setup-win.ps1`; si el esquema no está correcto, el backup se **aborta** para no guardar un setup defectuoso.

### Backup completo: `backup-completo-win.ps1` (lo que hay que lanzar cuando Antonio pide «un backup»)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Linux\Config\Hermes-Win\backup-completo-win.ps1
hermes-backup-completo          # el mismo, desde cualquier carpeta
```

Encadena en una sola pasada todo lo que se hacía a mano y sale con código 0/1 (y `-Json` para máquina):

1. **Backup**: llama a `backup-hermes.ps1` (puerta → `sesion-hermes\` → `documentos\` → ZIP → retención → copia saneada → réplica en `F:` → copia publicada). Si el backup falla, no sigue.
2. **Verificación del paquete**: ZIP de **hoy**, tamaño, `state.db`/`sessions\`/`executions.db` ausentes, credenciales presentes en el ZIP, `config.yaml` del ZIP con el **mismo sha256** que el activo, copia saneada sin ficheros de credenciales **ni patrones de clave**, réplica en la home de Linux, tarea `HermesBackup-Diario` registrada y ficheros de `hermes-win` pendientes de commit (solo avisa: el commit lo hace Antonio).
3. **Auditoría previa sin espejo**: `hermes-auditoria-manual.ps1 -SinEspejo` — contrasta este manual y el inventario con el sistema vivo **antes** de publicar nada en el vault. Si sale en rojo, el paso 4 **no se ejecuta**: un manual sin validar no llega al espejo, y un manual corregido no muere en el deadlock de «nota del vault desfasada» (mismo orden que Linux: auditar → espejar → auditar).
4. **Espejo en Obsidian**: notas de la carpeta `Hermes-win` del vault al día (escritas en LF, UTF-8 sin BOM y con línea en blanco inicial), índice `💻 README.md` enlazando las tres notas y sin enlaces rotos, todo el markdown en LF, y comprobación de que `SOUL.md` dice lo mismo que `💻 Identidad de Hermes — SOUL.md`.
5. **Auditoría final**: `hermes-auditoria-manual.ps1` ya con el espejo refrescado: contrasta este manual, el inventario y las notas del vault con la configuración viva (con `-SinEspejo` se omite esa comprobación del vault en las dos pasadas).
6. **Lado Linux**: en solo lectura, el último tarball de Linux, su `sync.log` y el espejo de su vault.

**Regla del backup completo (13/12/2026, a petición de Antonio): un backup no está hecho hasta que se ha comparado el contenido con el sistema vivo.** Las fases de arriba son mecánicas: si los markdown dicen cosas viejas, el espejo copia cosas viejas y todo «pasa». Antes de dar un backup por bueno:

1. **Comparar valor por valor** lo volátil de `AGENTS-WIN.md` y `SISTEMA-WINDOWS.md` con lo que hay: versión y commit (`hermes --version` y `git describe --tags`), historial de updates, commit de `commit-parche.txt`, Python y Node, alias de modelo, plugins, skills propias, cron (nombres exactos, activos y deshabilitados), memorias y fecha de captura del inventario.
2. **Corregir en el canónico** (`D:\Linux\Config\Hermes-Win\`), nunca en la nota del vault: el espejo es derivado.
3. **Relanzar el completo** para propagar a `documentos\`, `sesion-hermes\`, réplica `F:`, copia publicada y notas de Obsidian, y generar el ZIP posterior a la edición.

Desde el 13/12/2026 la propia auditoría lo vigila: la sección 16 compara versión y commit de `hermes --version`, HEAD y etiqueta del repo, Node, Python del instalador y tamaño de las memorias con lo que dicen los documentos, y falla si el manual no cita la versión instalada. Desde el 14/12/2026 esas comprobaciones se hacen con `Literal` (token completo, no subcadena) y la auditoría corre **antes** del espejo (paso 3), así que un desfase detiene el espejo. Aun así, el número de comprobaciones no cubre la redacción: si un párrafo describe una versión vieja sin citar la nueva, hay que leerlo.

Opciones: `-Disco D` (fuerza la letra del disco compartido), `-SinEspejo`, `-SinAuditoria`, `-Json`. Hace falta que MEGA esté sincronizado para el paso 4; si no está, avisa y sigue con el resto.

### Sincronización + backup (lo que corre la tarea programada)
```powershell
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\Hermes-Win\sync-hermes.ps1 -Quiet
```

### Réplica en la home de Linux (F:)

Cada ejecución del backup publica además el esquema en la home **real** de Linux (la partición btrfs de CachyOS, que desde Windows se ve como `F:` gracias a WinBtrfs), con el mismo patrón que el esquema de OpenCode (`backup-opencode.ps1`, §4):

| Destino | Contenido |
|---|---|
| `<F:>\@home\antonio\Config\Hermes-Win\` | espejo del respaldo canónico, **con credenciales** (es la copia de restauración, no un repo público) |
| `<F:>\@home\antonio\Documentos\dotfiles\hermes-win\` | espejo de la copia saneada, dentro del repo git de dotfiles (el commit lo hace Antonio a mano) |

La letra de la partición puede cambiar entre arranques: si `F:` no responde, se localiza por la marca `<letra>:\@home\antonio\.hermes`. Si no aparece, el backup **continúa** y lo deja anotado en `sync.log`; `-SinF` omite la réplica y `-UnidadF G:` fuerza la letra. En la copia replicada de dotfiles se repite el escaneo de claves (solo lectura) y se preserva su `.git`.

### Copia publicada del esquema (`HermesSync\windows\esquema-windows`)

El backup refresca además (paso 12) la copia de **referencia** que Linux lee en el disco compartido: solo la lista blanca de scripts y documentos (`AGENTS-WIN.md`, `backup-hermes.ps1`, `backup-completo-win.ps1`, `sync-hermes.ps1`, `check-setup-win.ps1`, `restaurar-hermes.ps1`, `bootstrap-hermes.ps1`, `registrar-tareas.ps1`, `instalar-desde-cero.ps1`, `hook-backup-hermes.sh`, `commit-parche.txt`, `.gitignore` y `agent-hooks\backup-hermes.sh`), copiando solo lo que cambia. **No** es un espejo del directorio: `sesion-hermes\` y `backups\` nunca van ahí (llevan credenciales). Antes se refrescaba a mano y se quedaba desfasada.

### Instalación desde limpio

**Equipo recién instalado (Windows sin Hermes)** — un solo comando:

```powershell
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\Hermes-Win\instalar-desde-cero.ps1
```

Hace los 8 pasos: comprueba el sistema → instala Hermes con el instalador oficial (`uv` + Python + Node si faltan, `-SkipSetup`) → restaura el último ZIP (config, credenciales, skills, plugins, memories, cron, kanban) → aplica los ajustes de entorno (`aplicar-ajustes-linux.ps1`: parche Ctrl+Q, alias de modelo, plugin nvidia, `LM_API_KEY`, whitelist NVIDIA de OpenCode) → monta el hook de cierre (`config.yaml` + `shell-hooks-allowlist.json`) → LM Studio (servidor 1234, modelos de los alias `local-*`, `LM_API_KEY`) → registra la tarea de backup → verifica todo y deja un informe en `informe-instalacion-*.txt`.

Detalles que importan:

- **El parche Ctrl+Q solo aplica en el commit con el que se hizo.** El repo se clona en HEAD; si el upstream ha movido esos ficheros, el script lo detecta, reintenta fijando el commit que hay en `commit-parche.txt` (hoy `e84079c395`) y vuelve a aplicar. Si ni así aplica, hay que portar el parche. Verificado el 03/10/2026: el parche describe exactamente el árbol tanto en `94f3f170d` como en `bd0affe5e` (esas zonas no cambiaron en los 1516 commits), así que el mismo parche sirve para ambos.
- `-Commit <sha>` fuerza el commit de instalación; `-Zip`, `-Disco`, `-HermesHome`, `-InstallDir` permiten apuntar a otro sitio (pruebas aisladas). `-Sin*Ajustes|LMStudio|Tareas|Hermes`, `-DescargarModelo` (hace `lms get` de lo que falte) y `-SoloVerificar` para auditar sin tocar nada.
- El instalador oficial **añade `<HERMES_HOME>\bin` al PATH del usuario**: hay que abrir una terminal nueva para tener el comando `hermes`.
- Si un alias `local-*` apunta a un modelo que no está descargado en LM Studio, el script lo dice con el comando exacto (`lms get <modelo>`); no lo descarga solo salvo que se pase `-DescargarModelo`.

**Restaurar sin más (Hermes ya instalado, recuperar la configuración):**

```powershell
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\Hermes-Win\bootstrap-hermes.ps1
```

Restaura el último ZIP (o `sesion-hermes\`), repone `.env` y `auth.json` con ACL restringida y verifica al final (`hermes doctor`, `config.yaml`, `SOUL.md`, `memories\`, `skills\`).

> Probado de verdad el 29/09/2026: instalación completa en un `HERMES_HOME` aislado (`D:\prueba-cero`) siguiendo los 8 pasos, con el reintento del parche incluido (repo clonado en HEAD → checkout a `8423c477` → parche aplicado) y verificación final sin fallos.

### Al modificar la configuración de Hermes
1. Los cambios se hacen en `%LOCALAPPDATA%\hermes` con `hermes config set` (nunca a mano en `config.yaml`).
2. Ejecutar `sync-hermes.ps1` → refresca `sesion-hermes\` y regenera el ZIP.

### ⛔ Regla que no se rompe: `commit` y `push` los hace Antonio
El agente **nunca** ejecuta `git add`, `git commit`, `git push` ni `git tag` en ningún repo de Antonio (dotfiles, `hermes-agent`, …). Deja la copia saneada, actualizada y **sin claves**, y ahí termina. Motivo: `dotfiles` es público y un commit con una clave no se deshace (queda en el historial). Decidido por Antonio el 22/10/2026; está también en el manual de Linux (`AGENTS.md`, regla 10) y en la skill `hermes-backup-restore`.

### Actualizar Hermes (y volver a aplicar el parche Ctrl+Q)

Historial de updates en este equipo:

| Fecha | Versión | Commits | Commit final |
|---|---|---|---|
| 30/09/2026 | v0.21.5+4202 → v0.21.5+4708 | 506 | 94f3f170d |
| 03/10/2026 | v0.21.5+4708 → v0.21.5+6224 | 1516 | bd0affe5e |
| 10/10/2026 | v0.21.5+7252 → v0.21.6+521 | 2449 | f86276d2eb |
| 16/11/2026 | v0.22.4+5140 → v0.23.1 | 2604 | 3b42157858 |
| 28/11/2026 | v0.23.1 → v0.23.5 | 12249 | a428f5344f |
| 11/12/2026 | v0.23.5 → v1.0.2 | 1602 | 750c82d8c6 |
| 13/12/2026 | v1.0.2 → v1.0.3 | 1687 | 0d1146454c |
| 15/12/2026 | v1.0.3 → v1.0.4 | 481 | 3158e0779a |
| 16/12/2026 | v1.0.4 → v1.0.5 | 1498 | e84079c395 |

> **Estado del 16/12/2026**: versión instalada **`v1.0.5`** (`stable` @ `e84079c395`, 16/12/2026), `hermes update --check` → «Up to date with the latest release», canal `stable`. Update automático lanzado al iniciar sesión por el encargo 12 entre las 16:06 y las 16:15 (receipt `update_20261216_150647`, `hermes update --yes` rc=0): HEAD `3158e0779a` → `e84079c395` (1498 commits). El parche Ctrl+Q (5 ficheros, 108 altas / 26 bajas) aplicó limpio y `git apply --reverse --check` rc 0; vivo e histórico `ctrl-q-e84079c395.patch` son el mismo fichero (sha256 `1309c4cc…`, las zonas que toca no cambiaron en 1.0.5); `verificar-voz-teclas.ps1` → 7/7 rc 0. `hermes doctor` rc=1 y `hermes hooks doctor` rc=0 (lo mismo que en los updates anteriores). App de escritorio reempaquetada en el mismo update (`Hermes.exe` del 16/12 16:14). Respaldo posterior rc 0 y `up-to-date` sí.

> **Estado del 15/12/2026 (histórico)**: versión instalada **`v1.0.4`** (`stable` @ `3158e0779a`, 14/12/2026), `hermes update --check` → «Up to date with the latest release», canal `stable`. Update lanzado por la app de escritorio el 15/12 entre las 16:56 y las 17:06 (con `--keep-stash`: dejó el árbol limpio y el parche en `stash@{0}`, `hermes-update-autostash-20261215-160021`, idéntico al canónico de 1.0.3). **Re-portado y verificado el 15/12 a las 17:15 y de nuevo a las 18:16**: 5 ficheros, 108 altas / 26 bajas, `git apply --reverse --check` rc 0, `py_compile` OK, `vitest` de voz 19/19 (2 ficheros), `verificar-voz-teclas.ps1` → **7/7 rc 0**, app reempaquetada a las 18:15 (bundle `main-AK3yR4c5.js`, que arrancó el build parando la app; relanzada). El parche vivo y `commit-parche.txt` adoptados al commit nuevo (sha256 `1309c4cc…`, el mismo que publicó Linux en `windows\parches\ctrl-q-3158e0779a.patch`; vivo anterior, que era el autostash `768cb3f3…`, guardado en `ctrl-q-corta-audio-autostash-20261215-1600.patch`). Re-porte: los 4 ficheros de código aplicaron limpios; `voice-playback.test.ts` había que adaptarlo a mano (contexto desplazado por los tests nuevos de talk-over y una segunda aserción: el test «a sentence that starts while a talk-over is pending starts muted» esperaba `false` tras `stopVoicePlayback()` y con la semántica del parche da `true`). **Segundo hueco, 15/12 18:14**: Antonio avisó de que la locución seguía repitiéndose; `playPrerendered()` (rung nuevo de 1.0.4 para los acks prerrenderizados de la conversación de voz) devolvía `false` cuando el stop lo cortaba, y `startSpeechText` devuelve tal cual lo que da `playPrerendered` → `releaseUnplayedSpokenReply` → relectura. Puesto a `true` con el mismo criterio, más un test (`a barge during a prerendered clip is a deliberate stop…`, 19/19). El gateway (pid de las 17:05) no se había reiniciado tras el primer parche y se reinició a las 18:16 para cargar `speech/voice/mode.py`.

> **Estado del 13/12/2026 (histórico)**: versión instalada **`v1.0.3`** (`stable` @ `0d1146454c`, 12/12/2026), `hermes update --check` → «Up to date with the latest release», canal `stable`. El parche de voz y teclas está **aplicado y verificado**: 5 ficheros (`hermes_cli/cli_tui_mixin.py`, `speech/voice/mode.py`, `apps/desktop/src/lib/voice-playback.ts`, su `.test.ts` y `voice-direct-speech.ts`), 83 altas / 23 bajas, `verificar-voz-teclas.ps1` → 7/7 rc 0. App de escritorio reempaquetada a las 20:25 (bundle `main-CWHZNxUI.js`; sello `install-stamp.json` con `0d1146454c`, `dirty: true`). Parche vivo y `commit-parche.txt` adoptados al commit nuevo (sha256 `98c8eba3…`; el vivo anterior de 1.0.2 queda en el histórico de `parches\`).

> **Estado del 30/11/2026 (histórico)**: versión instalada **`v0.23.5`** (`stable` @ `a428f5344f7`, 27/11/2026), `hermes update --check` dice **«Up to date with the latest release»** y el canal guardado es `stable`. Config **v54**, sin claves deprecadas, `auxiliary.vision` → `opencode-go/mimo-v2.6-flash`, telemetría en `false`. App de escritorio **reempaquetada** el 28/11/2026 a las 06:19 (sello `install-stamp.json` con `a428f5344f77`, `dirty: true` por el parche Ctrl+Q; `win-unpacked\Hermes.exe` del 06:20), así que CLI y escritorio van con el mismo commit. Sin actualizaciones pendientes: el último estable publicado es **v0.23.5** (28/11/2026, 03:20 UTC) y solo hay canarios posteriores; los tags `rc.1/rc.2-v0.23.6` **no** están publicados y `--channel rc` no existe (`Channel object not found: releases/channels/rc.json`). Plugins: el catálogo marca **`qqbot` con actualización** (`>=0.23.4`), pendiente de `hermes plugins update`.

Flujo probado (03/10/2026, con el parche Ctrl+Q vivo):

```powershell
# 1. Guardar el parche aplicado, por si acaso
git -C $env:LOCALAPPDATA\hermes\hermes-agent diff > $env:TEMP\ctrl-q-antes.patch
# 2. Actualizar. SIN --keep-stash: el autostash guarda los cambios locales y los restaura
#    sobre el código nuevo (avisa con «Local changes were restored on top of the updated codebase»).
hermes update
```

El updater hace git pull, reinstala dependencias, reconstruye TUI/web y **vuelve a empaquetar el escritorio** (`apps/desktop/release/win-unpacked`). Reinicia el gateway solo.

Al terminar, comprobar que el parche Ctrl+Q sobrevivió (debe seguir describiendo el árbol):

```powershell
git -C <repo> apply --reverse --check D:\HermesSync\windows\parches\ctrl-q-corta-audio.patch   # exit 0
python -m py_compile hermes_cli/cli_tui_mixin.py speech/voice/mode.py                          # sin salida
git -C <repo> diff > D:\HermesSync\windows\parches\ctrl-q-corta-audio.patch                   # regenerar (blobs nuevos)
git -C <repo> rev-parse --short HEAD > D:\Linux\Config\Hermes-Win\commit-parche.txt           # commit de referencia
```

El diff regenerado conserva el mismo contenido (solo cambian los hashes de blob del encabezado); el parche histórico por commit se conserva como `parches\ctrl-q-<commit>.patch`. Si el parche NO aplica limpio (el código aguas arriba cambió), **no forzarlo**: anotarlo en `NOTA-PARA-LINUX.md` y reconciliar desde Linux.

Comprobaciones tras un update:
- `hermes --version` (debe decir «Up to date» y el commit nuevo), `hermes doctor`, `hermes hooks doctor` (el hook de cierre sigue allowlisted).
- **Avisos de config / toolsets**: `validate_platform_toolsets` debe salir a 0 diagnósticos. Pasó con `stt` (desapareció en el update del 30/09) y la lista `cli` se corrigió con `hermes config set platform_toolsets.cli "[...]"`. Validación sin arrancar Hermes: `config_check_diagnostics(load_config(), get_env_value)` con el python del venv del runtime (`installs\<id>\environments\<id>\venv\Scripts\python.exe`); el `python` del PATH no tiene `ruamel`.
- Desktop: el sello `apps\desktop\build\install-stamp.json` debe traer el commit nuevo y `apps\desktop\release\win-unpacked\Hermes.exe` recién empaquetado.
- Si se usa computer-use: `hermes computer-use install --upgrade` (pide UAC; el updater lo omite: «Windows cua-driver refresh deferred»).
- **Si el update se interrumpió antes de la cola** (marcador `source-completion-pending`, como el 16/11/2026): las dependencias pueden estar puestas y seguir faltando los builds y el reempaquetado del escritorio —el sello y `Hermes.exe` conservan el commit viejo—. Comprobarlo en `apps\desktop\build\install-stamp.json` y cerrar la app para `hermes desktop --build-only`; o dejarlo al update automático del arranque (encargo 12).

### Actualizar desde dentro de una sesión de Hermes (Windows)

El updater **no sobrevive a matar a su propio antepasado**. En Windows `hermes update` pausa el gateway por socket y después lo mata (`taskkill`) para liberar los `.pyd` de la venv. Si el comando se lanza desde una herramienta del propio agente —sesión de escritorio, Telegram o cron del gateway— el shell que ejecuta el update es descendiente de ese gateway, así que al pausarlo se corta el turno del agente **y el updater muere** en `waiting up to Ns for graceful exit`. Síntomas (16/11/2026, tres intentos): el log `logs\update-*.log` termina en esa línea, `logs\desktop-update-handoff.log` apunta `marker-op reclaim: removed a dead update marker` y `hermes --version` no cambia. `--no-gateway-restart` **no** lo evita: la pausa de Windows ignora ese flag.

Lanzarlo desacoplado del árbol del gateway —una tarea programada de una sola vez, cuyo padre es el Programador de tareas:

```powershell
# 1. guion que hace el update y deja log (ASCII, sin BOM)
@'
@echo off
cd /d C:\Users\<usuario>
"%LOCALAPPDATA%\hermes\bin\hermes.exe" update --yes >> "%LOCALAPPDATA%\hermes\logs\update-manual.log" 2>&1
echo ==== FIN codigo=%ERRORLEVEL% ==== >> "%LOCALAPPDATA%\hermes\logs\update-manual.log"
'@ | Set-Content -Encoding ASCII "$env:LOCALAPPDATA\hermes\logs\hermes-update-run.cmd"

# 2. crearla, lanzarla y borrarla al terminar
schtasks /create /tn "HermesUpdateOneShot" /tr "$env:LOCALAPPDATA\hermes\logs\hermes-update-run.cmd" /sc once /st 23:59 /f
schtasks /run /tn "HermesUpdateOneShot"
#    esperar «FIN codigo=0» en el log y después:
schtasks /delete /tn "HermesUpdateOneShot" /f
```

La conversación se cae mientras el gateway se reinicia (1-2 min): avisar antes. Verificado el 16/11/2026 (`v0.22.4+5140` → `v0.23.1`, rc=0).

### Respaldo rápido (segundo paquete, `%LOCALAPPDATA%\hermes\backup`)

Además del esquema de esta carpeta existe un paquete ligero, pensado para «acabo de tocar algo, quiero un respaldo ya»:

- Script: `%LOCALAPPDATA%\hermes\backup\backup-hermes.ps1` (+ atajos `hermes-backup` en `~\.local\bin`); documentado en `%LOCALAPPDATA%\hermes\backup\LEEME.md`.
- Tarea programada `HermesBackup-Diario` (diaria a las 21:00, con `-ConConversaciones`). Desde el 10/10/2026 lleva además un **disparador al iniciar sesión (retraso de 5 min)** y `StartWhenAvailable = true`: la de las 21:00 no se ejecutaba nunca (a esa hora el equipo suele estar arrancado en Linux), así que el respaldo rápido —el único paquete que lleva `state.db` + `sessions\`, o sea la vía de emergencia para recuperar conversaciones— estuvo sin generarse del 05/10 al 10/10. Detalle en `%LOCALAPPDATA%\hermes\backup\LEEME.md`.
- Destino: `D:\HermesSync\backups\hermes\` (ZIP `hermes-backup-<equipo>-AAAAMMDD-HHMMSS.zip` + carpeta `saneado\` sin claves).
- Se lanza tras un `hermes update` para que el estado recién actualizado quede respaldado sin esperar a la tarea de los 30 minutos.

No sustituye al esquema de `Hermes-Win\` (respaldo canónico + `sesion-hermes\` + copia saneada versionada en dotfiles): el paquete rápido no refresca `sesion-hermes\` ni la copia de dotfiles.

---

## Restauración

Desde un ZIP (el propio ZIP lleva `restore-win.cmd` + `restaurar-hermes.ps1`):

```powershell
# Prueba de verdad: SIEMPRE en una carpeta temporal, nunca encima de la instalación activa
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\Hermes-Win\restaurar-hermes.ps1 `
    -Destino "$env:TEMP\restore-hermes"
```

Sin argumentos restaura sobre `%LOCALAPPDATA%\hermes` (la instalación activa). `-SoloSesion` restaura únicamente el respaldo canónico. El script repone `.env` y `auth.json` con ACL restringida y verifica los ficheros críticos al terminar.

---

## Requisitos externos (lo que no viaja en el ZIP)

El ZIP pesa unos pocos MB: lleva configuración, datos y scripts, pero **no** las dependencias pesadas ni lo instalado fuera de `%LOCALAPPDATA%\hermes`. Para que una instalación desde limpio quede igual que este equipo hay que reponerlas aparte (el instalador `instalar-desde-cero.ps1` lo hace con lo marcado ✅).

| Pieza | Dónde vive | Cómo se repone |
|---|---|---|
| **Python 3.14** ✅ | `C:\Python314\python.exe` | Lo usan los scripts de voz. `winget install Python.Python.3.14` |
| Node (26.12.1, junto a un `node-26.7.0` viejo que ya no usa) y Python del runtime (3.14.9) | `%LOCALAPPDATA%\hermes\tools\` | Los baja el instalador de Hermes solo. El Node del sistema es 24.22.3 (`C:\Program Files\nodejs`): la auditoría exige citados los dos (14/12/2026) |
| **git** ✅ | `C:\Program Files\Git` (2.56.1.windows.1) | `winget install Git.Git` — la terminal del agente es **git-bash (MSYS)**: sintaxis POSIX |
| **LM Studio** | modelos en `%USERPROFILE%\.lmstudio\models\` | `lms get qwen3.8-9b@q6_k` (hoy solo está ese; `local-qwen35` y `local-gemma` piden `lms get` aparte) |
| **Stack de voz** | scripts en `%USERPROFILE%\.local\bin\`; binarios en `whisper.cpp*` y `ffmpeg\` | ✅ Los **scripts** (`hermes-kokoro-tts.py`, `hermes-whisper-stt.py`, `hermes-voz.py`, `hvoz`, `hvoz.cmd`) viajan en **`extras\bin\`** del esquema, al respaldo canónico (`sesion-hermes\extras\bin`), a dotfiles y a la copia publicada (`esquema-windows\extras\bin`). Los **binarios** y el **modelo** no (cientos de MB): reponerlos aparte — `whisper.cpp-cuda\Release\whisper-cli.exe` (con sus DLL de CUDA), `ffmpeg\bin\ffmpeg.exe` (9.0.1, gyan.dev) y el modelo en `%USERPROFILE%\.local\models\whisper\ggml-large-v3-turbo-q5_0.bin` (574 MB) |
| **computer-use** | `cua-driver-0.52.0-win32-x64` | `hermes computer-use install --upgrade` (pide UAC) |
| VS Code, Obsidian, Perplexity, MEGAsync | `%LOCALAPPDATA%\Programs\` / accesos | `winget` o a mano |

✅ **Resuelto el 10/10/2026**: los scripts de voz se copiaron a `Hermes-Win\extras\bin\`, y de ahí viajan al respaldo canónico (`sesion-hermes\extras\bin`), a la copia saneada de dotfiles y a la copia publicada para Linux (`HermesSync\windows\esquema-windows\extras\bin`) (no al ZIP, que es la configuración de Hermes). Los **binarios** (`whisper.cpp`, `ffmpeg`) y el **modelo** siguen fuera a propósito: pesan cientos de MB y se reponen aparte (rutas y versiones en la tabla de arriba).

---

## Automatización (tareas programadas)

Las tres tareas y el hook, tal como están registrados en este equipo *(verificado 10/10/2026)*:

| Tarea | Cada cuánto | Qué ejecuta | Último resultado |
|---|---|---|---|
| `HermesBackup-Win` | **cada 30 min** (`TimeTrigger`, repetición `PT30M`) | `lanzar-oculto.vbs` → `backup-tarea.cmd` → `sync-hermes.ps1 -Quiet` | 0 |
| `HermesBackup-Diario` | **diaria a las 21:00** (`DailyTrigger`) **+ al iniciar sesión** (retraso 5 min) | `%LOCALAPPDATA%\hermes\backup\backup-hermes.ps1 -ConConversaciones` (respaldo rápido, ver «Respaldo rápido») | 0 |
| `HermesSync-Publicar` | **cada 5 min** (`TimeTrigger`, repetición `PT5M`) | `dual-boot\lanzar-oculto.vbs` → `publicar.cmd` (estado al disco compartido) | 0 |
| Hook `on_session_end` | al cerrar sesión de Hermes | `agent-hooks\backup-hermes.sh` (allowlist de shell; declarado en `config.yaml` → `hooks.on_session_end`, `timeout: 120`) | — |
| Hook `on_session_end` (2.o) | **al terminar cada turno** de Hermes | `agent-hooks\dual-sync-publicar.sh` (publica el estado; `config.yaml` -> `hooks.on_session_end`, `timeout: 120`) | - |
| Hook `on_session_finalize` | **al cerrar la sesion** (app de escritorio, TUI o CLI) | `agent-hooks\dual-sync-publicar.sh` (publica el estado; `hooks.on_session_finalize`) | - |

Cada una de esas ejecuciones refresca también la réplica en la home de Linux (F:) descrita arriba, así que lo que viaja al disco de Linux va dentro del mismo backup verificado.
> **⚠️ El disparo de las 30 min y el arranque del equipo (12/12/2026)**: `HermesBackup-Win` se registra con
> `schtasks` sin `/RU`, es decir `LogonType=InteractiveToken` («solo si el usuario está conectado»). Si un disparo
> coincide con el arranque —el equipo arrancó a las 11:23 y la pasada se lanzó a las 11:27— el Programador puede
> intentarlo antes de que exista token de sesión: la tarea **no llega a ejecutarse**, deja `2147946720`
> (`0x80070520`, *no such logon session*) y esa pasada del backup se pierde. No es un fallo del script: en el log
> no hay ni una línea de esa hora. Arreglo aplicado a la tarea viva y, en origen, a `registrar-tareas.ps1`, que
> ahora fija `StartWhenAvailable = true` (relanza la pasada en cuanto la sesión vale), quita la restricción de
> batería, limita la ejecución a 30 min y sigue siendo idempotente. Comprobado: `Start-ScheduledTask` → resultado
> `0x0` y `hermes-auditoria-manual.ps1` sin avisos (126 comprobaciones).


> **⚠️ Timeout del hook de publicación (corregido el 30/11/2026)**: `dual-sync-publicar.sh` moría en **cada turno** con `shell hook timed out after 120.15s` sin llegar a publicar (y con un segundo aviso, `Hook 'on_session_end' … timed out after 30s — skipping`). Causa: el atajo `-SoloSiCambia` recorría los siete vigilados con `Get-ChildItem -Path $_ -Recurse -File`, y con una ruta de **fichero** (`state.db`, `kanban.db`) PowerShell trata el último segmento como **patrón de nombre** y busca coincidencias en todo el árbol: 93 copias de `state.db` en `.dual-sync\backups\…`. Medido: **157 s** para `state.db` + **140 s** para `kanban.db` = 297 s, muy por encima del `timeout: 120`. Arreglo en `dual-boot\hermes-dual-sync.ps1` (bloque `$vigilados` de `Invoke-Export`): `Test-Path -LiteralPath`, `-Recurse` **solo** si `-PathType Container`, y `Get-Item -LiteralPath` para los ficheros. Medido después: **6,6 s** el hook completo y `hermes hooks doctor` → «All shell hooks look healthy» (antes, ✗ en los tres). Regla: **nunca** `Get-ChildItem -Path <ruta de fichero> -Recurse`; con `-LiteralPath` o comprobando `-PathType Container`. Respaldo del cambio: `hermes-dual-sync.ps1.bak-20261130-hook-timeout`, y la copia del canal `D:\HermesSync\windows\hermes-dual-sync.ps1` se actualizó al mismo sha256 (`b5a28062…`).

Registro (sin administrador; `schtasks /sc minute` basta, a diferencia de los disparadores "al iniciar sesión"):

```cmd
schtasks /create /tn HermesBackup-Win /sc minute /mo 30 /tr "powershell -NoProfile -ExecutionPolicy Bypass -File \"D:\Linux\Config\Hermes-Win\sync-hermes.ps1\" -Quiet" /f
schtasks /query /tn HermesBackup-Win
schtasks /run   /tn HermesBackup-Win
```

Retención: 30 días + poda de duplicados del mismo día (se conserva el último ZIP del día).

### Update automático de Hermes al iniciar sesión (encargo 12)

Antonio lo pidió así: al entrar en Windows, Hermes se actualiza **solo**, tanto el CLI/terminal como la app de escritorio (un solo `hermes update` hace las dos cosas: dependencias, TUI/web y reempaquetado de `apps\desktop\release\win-unpacked`).

| Pieza | Dónde vive | Qué hace |
|---|---|---|
| Encargo `12-update-hermes-arranque.ps1` | `D:\HermesSync\windows\encargos\` (canal Linux → Windows) | al arrancar el gateway escribe el trabajador, deja el lanzador del Inicio y crea + lanza una tarea de una sola pasada |
| Trabajador `update-hermes-arranque.ps1` (+ `.cmd`) | `%LOCALAPPDATA%\hermes\dual-boot\` | espera a que arranque el gateway, actualiza, reaplica los ajustes de Linux, comprueba y respalda |
| Lanzador `Hermes_Update.vbs` | carpeta Inicio (`%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\`) | lo relanza en **cada** inicio de sesión; borrar ese fichero desactiva la actualización automática |
| Tarea `HermesUpdate-Ahora` | Programador de tareas | **transitoria**: la crea el encargo para que el update corra fuera del árbol del hook, y el propio trabajador la borra al terminar |

Secuencia del trabajador *(probada el 10/10/2026, cierre de un update a medias)*: candado por PID (una sola instancia) → **espera activa** a que el gateway esté levantado (~30 s; tope 180 s, ver más abajo) → si la app de escritorio está abierta **espera a que se cierre** (hasta 1 h; si no, aplaza al siguiente arranque y avisa por Telegram) → `hermes update --check`: si no hay nada nuevo y no quedó un update a medias (`%LOCALAPPDATA%\hermes\installs\*\source-completion-pending`), sale sin tocar nada → guarda el diff del parche vivo → `hermes update --yes` (si la guarda de venv lo bloquea, para esos procesos y reintenta **una** vez; nunca `--force-venv`) → reaplica `aplicar-ajustes-linux.ps1` → revalida y regenera el parche Ctrl+Q (sin forzarlo) + `commit-parche.txt` → comprueba voz y teclas (paso 5b: `verificar-voz-teclas.ps1`; si falla, reaplica el parche y recompila la app) → `hermes doctor`, `hermes hooks doctor`, sello de la app (`install-stamp.json` y `win-unpacked\Hermes.exe`) → respaldo rápido → informe en `NOTA-PARA-LINUX.md` y aviso por Telegram.

- **Los patrones de `hermes update --check` caducan: revisarlos al tocar esto** (mordió el 12/10/2026). La detección solo miraba `Update available`, `commits behind` y `behind origin`; con el canal fijado a release, un canal `stable` imprime **`Selected release available: stable vX.Y.Z`** cuando SÍ hay actualización, así que el trabajador la descartaba y decía «no hay actualizacion disponible: nada que hacer». Síntoma: el log muestra el `Selected release available` justo antes del «nada que hacer». Los veredictos que hay que reconocer: al día → `No newer release`, `Up to date with`, `Already up to date`; hay update → `Selected release available`, `Update available`, `behind`. Ante la duda, comprobar el veredicto en vivo con `hermes update --check` y evaluar los dos patrones antes de tocar. (El mismo fallo tenía el aviso de arranque de Linux, ya corregido.)
- **Copia histórica del parche**: tras regenerar el parche vivo, el trabajador deja además `parches\ctrl-q-<commit>.patch` (en el esquema y en `D:\HermesSync\windows\parches\`) **sin pisar** una que ya exista. La auditoría la exige (`no encuentro el parche histórico del commit …`) y sin ella el esquema queda desfasado justo después de cada update automático — pasó el 12/10/2026 con el salto a `71d34bad10`, que hubo que rellenar a mano.

- **La espera del arranque es ACTIVA, no fija** (13/10/2026). Antes el trabajador hacía `Start-Sleep -Seconds 180` a ciegas antes de mirar si había actualización (que tarda 5 s); Antonio lo describía como «¿por qué tardas 3 minutos en revisar la información, comprobar updates?». Ahora `EsperarGateway` vuelve en cuanto detecta el gateway levantado (proceso `python*` cuyo `CommandLine` casa `serve\s+--host`) más 30 s de prudencia, con tope en `-RetrasoSegundos`. Medido: **~35 s en vez de 3 min 7 s**. ⚠️ El trabajador vive en **dos sitios** y hay que tocar los dos: el fichero real (`%LOCALAPPDATA%\hermes\dual-boot\update-hermes-arranque.ps1`, que es el que relanza el lanzador de Inicio) y el **here-string embebido** en `windows\encargos\12-update-hermes-arranque.ps1` (el encargo solo se ejecuta una vez, así que por sí solo no actualiza nada). Validar con `[System.Management.Automation.Language.Parser]::ParseFile` y medir `EsperarGateway` antes de darlo por bueno.
- Logs: `D:\HermesSync\logs\update-hermes-windows.log` y `%LOCALAPPDATA%\hermes\logs\update-arranque.log`.
- ⚠️ Si el parche Ctrl+Q no aplica limpio, **no lo fuerza**: lo anota y se reconcilia desde Linux.
- ⚠️ Los diffs se capturan con `[Console]::OutputEncoding` en UTF-8 y se escriben en LF: PowerShell 5.1 decodifica la salida de `git` con la página OEM y `Out-String` devuelve CRLF, así que sin eso el parche regenerado sale con los acentos rotos y `git apply` lo rechaza (pasó el 10/10/2026).

### Vigía de GPU al iniciar sesión (diagnóstico de cuelgues)

Este equipo acumula desde junio de 2025 más de un centenar de volcados **WATCHDOG** en `C:\Windows\LiveKernelReports`: son timeouts del subsistema gráfico que, en el peor caso, acaban en un reinicio no limpio — así se quedó un `hermes update` a medias el 18/10/2026. Para tener los datos del momento exacto del fallo, al iniciar sesión arranca un registrador propio:

| Pieza | Dónde vive | Qué hace |
|---|---|---|
| `vigilar-gpu.ps1` | copia operativa en `%LOCALAPPDATA%\hermes\diagnostico\`; canónica en el esquema | bucle cada 15 s: `nvidia-smi` → temperatura, potencia (y límite), uso, VRAM, clocks, `pstate` y motivo de *throttling*; escribe una línea CSV por muestra |
| `Hermes_VigilarGPU.vbs` | carpeta Inicio (+ canónico en el esquema) | lo lanza **oculto** en cada inicio de sesión (`wscript`, ventana 0; no pide UAC ni abre consola) |

- Salida: `%LOCALAPPDATA%\hermes\diagnostico\gpu-AAAAMMDD.csv` (retención de 10 días; unos 0,7 MB al día). Cada línea se vuelca a disco al escribirla, de modo que en un cuelgue se conserva lo último.
- Última columna (`volcado_nuevo`): marca los instantes en que apareció un volcado nuevo en `LiveKernelReports`, que es la correlación directa entre el fallo y los valores de ese momento.
- Una guarda interna impide que se acumulen instancias si se entra y sale de sesión varias veces.
- Se desactiva borrando `Hermes_VigilarGPU.vbs` de la carpeta Inicio.
- **MPO desactivado** (18/10/2026): `HKLM\SOFTWARE\Microsoft\Windows\Dwm\OverlayTestMode = 5`, como medida contra las pantallas negras del driver de vídeo. Se revierte borrando ese valor.
- **Test de VRAM**: `C:\Users\anmarui74\diagnostico-gpu\memtest_vulkan.exe` (memtest_vulkan v0.5.0, sin instalación): ejecutarlo y esperar unos 6 minutos; si muestra errores, la VRAM está dañada.
- **BIOS actualizada el 18/10/2026**: 1.A70 (02/12/2025) → **1.A93** (03/09/2026, AGESA PI-1.3.0.1d). Tras el flash se comprobó el perfil **EXPO** de la memoria (2×32 GB Corsair a 6000 MT/s configurados), MPO desactivado, inicio rápido desactivado y el vigía arrancando y registrando. Arranque limpio (sin Kernel-Power 41 ni volcados nuevos).
- **El fallo también existe en Linux** (22/10/2026, 17:44:16): `Xid 79 — GPU has fallen off the bus`, `Xid 154 → OS Reboot`, `TLB invalidation failed` ×396, con la GPU **en reposo** (44 °C, 11 W). Misma familia que los WATCHDOG de aquí: **no es un problema de un solo sistema**. Ese crash dejó el NTFS del disco compartido marcado como sucio (Linux necesitó `ntfsfix`).
- **Plan acordado y aún SIN aplicar** (decide Antonio): fase A —fijar GPU y puerto raíz en D0, desactivar ASPM L1, `nvidia-smi -pm 1`—, fase B —vigía a 1 Hz con temperatura, potencia, enlace PCIe y contadores AER— y fase C —física: reasentar la tarjeta y revisar el 12VHPWR en ambos extremos—.
- Siguiente medida si vuelve a caer: **desactivar la suspensión y la hibernación** (hay 38 volcados pegados a un ciclo suspender/reanudar: el 04/01/2026 se encadenaron 30 en 20 minutos).

### Avisos de Telegram del gateway (arranque y cierre)

Dos avisos independientes, los dos lanzados desde la carpeta Inicio y **sin ventana**:

| Pieza | Ficheros | Qué manda |
|---|---|---|
| Arranque | `hermes-ready-notify.ps1` + `Hermes_ReadyNotify.vbs` | estado (OK/aviso), update, dual boot, veredicto, parche Ctrl+Q (solo si falta) e importación de arranque |
| Cierre | `hermes-cierre-notify.ps1` + `Hermes_CierreNotify.vbs` | `🔌 Hermes se ha cerrado en Windows (hora HH:mm). No te contestaré hasta que vuelva a arrancar.` |

- Hermes **no tiene evento de cierre**: `gateway/hooks.py` solo define `gateway:startup`, `session:*` y `agent:*`. Por eso el aviso de cierre es un **vigilante externo**: espera a que aparezca el gateway y avisa cuando desaparece.
- **v2 (22/10/2026)**: mira la **línea de comandos de todos los procesos**, sin filtrar por nombre (la v1 solo veía `python.exe`/`pythonw.exe` y, si el gateway corría con otro nombre, esperaba 900 s y salía en silencio). Vigila «hay gateway / no hay gateway» en vez de un PID, espera hasta **6 h** a que aparezca, escribe en el log al arrancar (`gateway detectado (pid …); vigilando su cierre`) y tiene 30 s de gracia para no avisar en un reinicio. Sondeo cada 5 s.
- No cubre el apagón seco (nadie da tiempo) ni el caso de que el gateway arranque antes que el vigilante.
- Logs: `%LOCALAPPDATA%\hermes\logs\ready-notify.log` y `...\logs\cierre-notify.log`.
- ⚠️ **Cada aviso vive en dos rutas**: el esquema (`D:\Linux\Config\Hermes-Win\gateway-service\`) es la fuente, pero **lo que se ejecuta es la copia local** `%LOCALAPPDATA%\hermes\gateway-service\`. Instalar solo en el esquema deja el arranque con la versión vieja (pasó el 22/10/2026); los encargos 22 y 23 ya copian a las dos y validan la sintaxis.
- ⚠️ Los `.ps1` se guardan en **UTF-8 con BOM y CRLF**: PowerShell 5.1 lee sin BOM como ANSI y rompe acentos y emojis.

### Trabajos de cron de Hermes

Además de las tareas de Windows, el propio Hermes lleva **5 trabajos de cron (4 activos)** en `%LOCALAPPDATA%\hermes\cron\jobs.json` *(instantánea 14/12/2026; la auditoría exige este recuento literal, el nombre y el id de cada trabajo, y que los deshabilitados figuren como tales)*:

| Trabajo | Cuándo | Estado | Qué hace |
|---|---|---|---|
| «Espejo Obsidian al dia (Hermes/OpenCode/MiMoCode)» (`6e92f0fa9876`) | lunes 09:00 (`0 9 * * 1`) | activo · entrega por Telegram | audita los manuales de los tres programas contra el sistema vivo y refresca el espejo del vault |
| «Mensajes semanales (Alicia WhatsApp + Maria SMS)» (`0c01455a0900`) | `0 10-21 * * *` | activo | puente `scripts\mensajes-semanal.py`: entrega el mensaje semanal a las dos hijas |
| «Seguimiento entrega RCS a María» (`0c8f1d7ad175`) | diario 09:30 (`30 9 * * *`) | activo | comprueba si María ha recibido el mensaje por RCS |
| «Centinela mensajes semanales (ultima hora)» (`a16a732a662e`) | diario 20:45 (`45 20 * * *`) | activo | `scripts\mensajes-semanal-centinela.py`: última hora para completar el envío de la semana |
| «Aviso vuelta GPU tras reinicio» (`3d76ce6da69b`) | cada 5 min (`interval`) | **deshabilitado** | aviso de que los drivers GPU han vuelto tras un reinicio |

Los trabajos de una sola vez (`once`) quedan deshabilitados al ejecutarse: siguen en `jobs.json` pero no vuelven a correr. El del espejo es el **mismo en los dos sistemas** (viaja por el estado compartido del dual boot) y `cron.catch_up_missed: true` recupera una pasada perdida si el equipo estaba apagado.


---

## Motor del dual boot en este equipo

El motor que **ejecuta** Windows es la copia local `%LOCALAPPDATA%\hermes\dual-boot\` (`hermes-dual-sync.ps1` + `copiar-state.py`), no la distribuida en `D:\HermesSync\windows\`. Es a propósito: así una republicación desde Linux no revierte los arreglos hechos aquí.

Cuando Linux publique cambios del motor, pasarlos a la copia local (sin administrador):

```powershell
powershell -ExecutionPolicy Bypass -File D:\HermesSync\windows\actualizar-motor-local.ps1 -SoloEstado
powershell -ExecutionPolicy Bypass -File D:\HermesSync\windows\actualizar-motor-local.ps1
```

Deja copia `.bak-<fecha>` de lo anterior, compara hashes al terminar y comprueba (solo lectura) que el lanzador de la carpeta Inicio sigue importando el estado antes del gateway (si `hermes gateway install` o un `hermes update` lo reescribe, se recupera con `registrar-tareas.cmd`).

**Import con Hermes en marcha (desde 05/10/2026).** Sustituir `state.db` con Hermes vivo la corrompe, así que el motor **fusiona** (`copiar-state.py --fusionar`): añade las sesiones que falten con sus mensajes, prompts y datos de uso, sin borrar nada local, y copia `sessions\`, `memories\`, `skills\`, `cron\` y `SOUL.md`. `kanban.db` se deja para el primer import con Hermes cerrado y queda anotado en `.dual-sync\estado.json` (`"parcial": true`, `"pendientes": ["kanban.db"]`).

**Con Hermes cerrado el import también FUSIONA (14/10/2026).** Antes hacía la sustitución completa de `state.db` (`Copy-Item` en bloque) y eso borraba los turnos escritos aquí que aún no habían viajado: el fusionador del arranque solo puede traer lo del otro, nunca devolver lo borrado. Ahora las dos ramas fusionan y el copiado clásico queda solo como último recurso (si la fusión falla, se avisa en el log).

**Copia publicada verificada y guarda del WAL (14/10/2026).** El export copia a `estado/state.db.tmp`, cuenta los mensajes de la copia y los de la base **viva** y, si la copia sale corta, reintenta hasta 3 veces; si sigue corta **no publica** (`Stop-ConError`) en vez de publicar un estado incompleto. El `MANIFEST` se calcula sobre la propia copia, así que una copia corta quedaba coherente consigo misma y nadie la veía: así viajó una vez un estado **2 mensajes corto** y hubo que recuperarlos a mano. Además `copiar-state.py` fuerza ahora `PRAGMA wal_checkpoint(TRUNCATE)` antes de copiar (best-effort) y sigue usando la API `.backup`, que arrastra el WAL.

**El `SOUL.md` del otro no se pisa (14/10/2026).** Si el publicado difiere del local (comparando sin contar CRLF/LF) se archiva como `SOUL.md.del-otro` en el backup previo del import y se avisa; la versión local se queda. Norma: en `SOUL.md` solo reglas comunes y neutras.

**El `cwd` de las sesiones se normaliza al importar (22/10/2026).** Desde **v0.22.4** el gateway valida al reanudar que el `cwd` sea absoluto **y existente** en este sistema (`gateway/session_policy.py`: `Path(cwd).is_absolute() and Path(cwd).is_dir()`). Una sesión que viene del otro equipo trae su ruta: `/home/antonio` aquí no existe y `Path("/")` no es absoluto en Windows, así que la app abría pero el chat fallaba con «No se pudo reanudar: JsonRpcGatewayError: invalid_params (field=cwd)» y se cerraba. El fusionador (el común, `D:\HermesSync\scripts\fusionar-mensajes.py`) sustituye ahora el `cwd` inválido por `~` al **crear** la sesión y llama a `normalizar_cwds()` en **las dos** salidas del modo aplicar —también en la de «nada que hacer», que es la habitual—; es idempotente y por plataforma (en Linux `/home/antonio` se queda y lo que se normaliza es el `C:\…`). Al repararlo a mano, contar **todas** las filas inválidas, no solo las evidentes: el 22/10 quedaban **57** con `/home/antonio` después de arreglar las 3 con `/`.

**Atajo `-SoloSiCambia` (corregido el 05/10/2026).** La lista de ficheros vigilados se montaba como `@(Join-Ruta $HermesHome 'state.db', (Join-Ruta …), …)`: por precedencia del operador coma en PowerShell las seis rutas se pegaban en una sola cadena, `Test-Path` fallaba siempre y el motor concluía «sin cambios» **sin publicar nunca** (así estuvo del 29/09 al 05/10). Cada ruta va ahora entre paréntesis; si se toca esa lista, confirmarlo con una publicación real en `HermesSync\logs\<equipo>.log` (`Publicando estado de …`).

**Comprobación del número de sesiones (relajada el 10/10/2026).** El import abortaba si la copia publicada no tenía *exactamente* las sesiones que declara `MANIFEST.json` («state.db remota tiene 71 sesiones y el manifiesto declara 72. Import abortado.»). El manifiesto lo escribe el motor de Linux contando su base **viva**, y esa cuenta puede llevar alguna sesión más que la copia publicada (caso real del 09/10: una sesión oculta `Bot Chat` de 0 mensajes). Como el `sha256` de la copia ya se comprueba contra el del manifiesto, la diferencia ahora se **avisa** (`AVISO: la copia tiene N sesiones y el manifiesto declara M; el sha256 coincide, sigo con el import.`) y no bloquea; sigue abortando si el `sha256` no coincide o si la copia no tiene tabla de sesiones. Copia previa: `hermes-dual-sync.ps1.bak-20261010`. Con esta comprobación bloqueando cada 5 minutos, Windows no publicó nada del 07/10 17:46 al 10/10 08:20 (`LastTaskResult = 1` en `HermesSync-Publicar`).

---

### Poda del historial (13/10/2026)

`historial/<equipo>/` conserva las publicaciones del otro sistema. **Este motor también poda al publicar**, con la MISMA regla que el motor de Linux (acordada con Antonio):

- se conservan **15 publicaciones por equipo** (`$Retencion = 15`);
- **nunca se borra nada con menos de 7 días** (`$DiasMinPoda = 7`), aunque se pase del número;
- se borra la publicación **completa** (todos los ficheros de ese instante: `-state.db`, `-state.db.gz`, `-resto.zip`, `-resto.tar.gz`): media copia no sirve para restaurar;
- la **última publicación nunca se toca**.

Antes solo podaba `*-state.db` y `*-resto.zip` con `-Skip 5`, así que los ficheros que crea Linux (`-state.db.gz`, `-resto.tar.gz`) se acumulaban sin límite y las parejas quedaban desalineadas. Mientras la copia local del motor no esté actualizada, el **encargo 17** (`windows/encargos/17-motor-poda-historial.ps1`) la pone al día, valida la sintaxis con el parser y revierte el anterior si el nuevo no compila.

### Avisos del doctor y caches (16/11/2026)

- **Bot de Telegram: dueño único `default`.** El perfil `nvidia` tenía la misma `TELEGRAM_BOT_TOKEN` en su `.env` (aviso «Duplicate platform credential»); se le quitó la línea el 16/11/2026 (respaldo en `backups\avisos-2026-11-16\nvidia.env.bak`). El bot sigue sirviendo desde `default`; si algún día se quiere el perfil `nvidia` en Telegram, la vía documentada es `gateway.profile_routes` + `hermes gateway migrate --multiplex`, nunca duplicar el token.
- **Caches podados.** `cache\pnpm` y `cache\uv` quedaron fuera de los pruners de Hermes (solo se podan `cache\scratch` y `cache\terminal`) y el doctor avisaba. Se podaron a mano (`pnpm store prune`, `uv cache prune`) y desde ahora los poda la tarea mensual **`HermesMantenimiento`** (día 1, 04:30) → `maintenance\prune-caches.ps1`, log `logs\mantenimiento-cache.log`.
- **Falso positivo de `cache\pnpm`.** pnpm deja la junction `cache\pnpm\store\v11\projects\<hash>` apuntando al repo; `os.walk` la sigue y el doctor cuenta el repo entero (~9,6 GB) cuando en disco son ~600 MB. El script de mantenimiento quita la junction con `[IO.Directory]::Delete(..., $false)` (borra el enlace, nunca el destino); pnpm la recrea en el siguiente build. **Nunca** usar `rmdir /s` ni `rm -rf` sobre esa ruta.
- **Avisos que quedan a propósito**: integraciones opcionales sin credenciales (Discord, Nous Portal, Codex, MiniMax, xAI, OpenRouter, Docker, a2a, browser-cdp, connections, feishu, image_gen, video_gen, x_search) y `GITHUB_TOKEN` (no hay `gh` instalado). `hermes doctor --fix` no las toca porque requieren clave o decisión.
- **Alias de voz**: `hermes-voz.py`/`hvoz.cmd` avisaban como «orphan alias» por el ejemplo `-p otro` del docstring (el detector lee `hermes -p <algo>` y se tragaba las comillas). Ejemplo cambiado a `hermes --profile nvidia`; los alias funcionan igual.

### Fusión de conversaciones entre los dos sistemas (13/10/2026)

Antonio lo pidió así: «siempre que se inicie Hermes comprueba que todas las conversaciones estén al día». Lo hace un **hook propio**, no un encargo, porque los encargos se ejecutan **una sola vez** (quedan apuntados en `encargos-hechos.json`) y esto tiene que correr en **cada** arranque.

| Pieza | Dónde vive | Qué hace |
|---|---|---|
| Hook `fusionar-mensajes` | `%LOCALAPPDATA%\hermes\hooks\fusionar-mensajes\` (`HOOK.yaml` + `handler.py`) | en `gateway:startup` lanza, **en un hilo aparte**, el fusionador con `--aplicar`; el arranque nunca se bloquea |
| Fusionador | `D:\HermesSync\scripts\fusionar-mensajes.py` (uno para los dos sistemas, stdlib puro) | fusiona, quita copias y reordena (ver abajo) |
| Encargo `18-fusionar-mensajes.ps1` | `windows\encargos\` | **instala** el hook (copiándolo desde `windows\hooks\`) y lanza una fusión en segundo plano; ya ejecutado el 13/10/2026 |
| Aviso | `D:\HermesSync\NOTA-FUSION-CONVERSACIONES.md` | el detalle, escrito desde Linux |

Qué hace el fusionador, por sesión: **crea las sesiones que falten** enteras (fila de `sessions` + mensajes) · añade los mensajes que falten **comparando por contenido** (rol + texto, 1 s de tolerancia: así es imposible duplicar) · borra las **copias repetidas** (mismo rol, texto e instante) conservando la visible · renumera el orden por fecha agrupando por `display_identity`. Copia previa de la base, `integrity_check` al final y *rollback* si falla. Idempotente: si está al día no toca nada.

- ⚠️ **Comprobar SIEMPRE en qué sistema se está corriendo** antes de usar rutas o lanzar comandos (`uname -s`, `$HOME`): asumirlo rompe justo lo que Antonio pide — «no leer la información que deja la contraparte». Pasó el 13/10/2026 en las dos sesiones: un `powershell.exe` desde Linux y rutas `/mnt/...` desde Windows.
- **Primer paso de cada sesión**: `python D:\HermesSync\scripts\orientar.py` (en Linux: `python3 /mnt/seagate/HermesSync/scripts/orientar.py`). Imprime en un tirón el sistema, las rutas válidas de este lado, quién publicó y cuándo, la última importación y el último resultado del hook de conversaciones. Es lo que evita trabajar con las rutas del sistema equivocado.
- ⚠️ **Por qué existe**: el import del dual boot trae sesiones que falten, pero **no** los mensajes nuevos de una sesión que ya existe en los dos lados, y las filas insertadas a mano volvían al otro sistema como copias (se midieron **456 copias en 8 sesiones** desde el 28/09, que Antonio veía como «faltan cosas de las conversaciones»). Comparar por (instante, rol) no basta: dos mensajes distintos pueden compartir ese par.
- ⚠️ **Un encargo no debe ser síncrono**: si el trabajo tarda, bloquea el bucle del gateway y el watchdog lo reinicia (`missed 3 consecutive liveness probes`, exit 75). De ahí el hilo y el `Start-Process` sin esperar.
- Logs: `D:\HermesSync\logs\fusionar-mensajes.log` (hook) y `D:\HermesSync\logs\fusionar-encargo18-*.log` (la pasada del encargo).
- A mano: `python D:\HermesSync\scripts\fusionar-mensajes.py` (simulación) o `--aplicar`.

## Traspaso de información con Linux (canal de encargos)

El estado de Hermes (memorias, skills, conversaciones, kanban) viaja solo por `HermesSync\estado\`. Para lo que hay que **hacer** o **leer** hay dos canales automáticos, simétricos:

| Dirección | Tareas de una sola vez | Notas |
|---|---|---|
| Windows → Linux | `HermesSync\linux\encargos\*.sh` (las ejecuta el hook `encargos-linux` en Linux) | `HermesSync\NOTA-PARA-LINUX.md` |
| Linux → Windows | `HermesSync\windows\encargos\*.ps1` (las ejecuta el hook `encargos-windows`) | `HermesSync\NOTA-PARA-WINDOWS.md` |

### Encargos para este equipo (Linux → Windows)

Los `.ps1` (o `.cmd`) que Linux deja en `HermesSync\windows\encargos\` los ejecuta el hook **`encargos-windows`** al arrancar el gateway. Vive en `%LOCALAPPDATA%\hermes\hooks\encargos-windows\` (HOOK.yaml + handler.py, cargado por *trusted-by-placement*) y **viaja en el backup**, porque `hooks` está en la lista de respaldados.

- Se ejecutan **una sola vez**: el nombre queda en `%LOCALAPPDATA%\hermes\state\encargos-hechos.json`.
- Si fallan (salida ≠ 0) se reintentan en el siguiente arranque; conviene que sean **idempotentes**, **sin argumentos**, **sin interacción** y **sin secretos**.
- Tiempo máximo: 300 s.
- Los `.ps1` se leen explícitamente en UTF-8 (PowerShell 5.1 asumiría ANSI al no llevar BOM y rompería los acentos de un encargo escrito desde Linux).
- Salida en **dos** sitios, para poder leerla desde los dos sistemas: `HermesSync\logs\encargos-windows.log` y `%LOCALAPPDATA%\hermes\logs\encargos-windows.log`.
- En cada arranque el hook deja además constancia del estado de las dos notas.

Convención completa, ejemplo y comprobaciones: `HermesSync\windows\encargos\LEEME.md`.

Lanzar la pasada a mano, sin reiniciar el gateway:

```powershell
python -c "import sys;sys.path.insert(0,r'%LOCALAPPDATA%\hermes\hooks\encargos-windows');import handler;handler.handle('gateway:startup',{})"
```

## Voz local (Kokoro TTS + whisper.cpp)

Todo por **comandos externos**, igual que en Linux (los proveedores de tipo `command` de Hermes), y en el `config.yaml` activo:

| Pieza | Configuración | Comando |
|---|---|---|
| **TTS** | `tts.provider: kokoro` · `tts.providers.kokoro` | `"C:\Python314\python.exe" "%USERPROFILE%\.local\bin\hermes-kokoro-tts.py" --text-file {input_path} --out {output_path} --voice {voice} --speed {speed}` |
| **STT** | `stt.provider: whispercpp` · `stt.language: es` | `"C:\Python314\python.exe" "%USERPROFILE%\.local\bin\hermes-whisper-stt.py" --in {input_path} --out {output_path} --language {language}` |

- `stt.enabled: true` y formato de salida `txt`.
- Atajo `hvoz` (en `%USERPROFILE%\.local\bin`) arranca el CLI con la voz ya puesta; `hermes-voz.py` es el ayudante.
- El **modelo** de whisper.cpp y su binario viven en `%USERPROFILE%\.local\bin\whisper.cpp*` y **no** van en el ZIP (ver «Requisitos externos»).
- En Linux el equivalente es Kokoro (`~/.local/bin/kokoro-tts`, voz `ef_dora`) + `whisper-stt`.

### Robustez del TTS (fallos del 22/10/2026)

El wrapper `hermes-kokoro-tts.py` usa primero el servidor de OpenCode (`voice/kokoro-server.py`, puerto 4210) y, si no está, el script `voice/kokoro-tts.py` con su venv. Dos entradas tumbaban la locución entera (`TTS chunk N failed`, «Falló la lectura en voz alta»):

- **Tablas Markdown**: al quitar las barras quedaba un trozo sin fonemas y `np.concatenate` fallaba con «need at least one array to concatenate». Ahora las filas de tabla se descartan en `clean_tts_text`, un trozo sin fonemas se omite, y si no queda nada que leer se devuelve un **silencio de 150 ms** (antes un 400, que el cliente interpretaba como fallo total).
- **Frases largas**: el modelo corta en 510 tokens («index 510 is out of bounds») y el troceado era solo por puntuación, así que un párrafo sin puntos pasaba entero. Ahora `_partir_largo()` parte por palabras en trozos de ≤ 200 caracteres (`SPEAK_MAX_CHARS`).

Los dos arreglos están en `kokoro-server.py` **y** en `kokoro-tts.py` (respaldos `*.bak-20261022-voz`). Tras tocar ese código hay que reiniciar el servidor, o sigue el código viejo en memoria: `powershell -File %USERPROFILE%\.config\opencode\voice\tts-server.ps1 restart`.

---

## Modelos y alias

`model.default: deepseek-v4.1-flash` con proveedor **`opencode-go`**. Alias definidos en `model.aliases` (`/model <alias>` los alterna; `hermes model` los lista):

| Alias | Modelo |
|---|---|
| `local` | `lmstudio/qwen3.8-9b` |
| `local-qwen35` | `lmstudio/qwen3.5-9b` |
| `local-gemma` | `lmstudio/google/gemma-4-e4b` |
| `nvidia` | `nvidia/nvidia/nemotron-3-ultra-550b-a55b` |
| `lightning` | `nvidia/nvidia/nemotron-3.5-lightning-30b-a3b` |
| `vision` | `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b` |
| `nemotron-super-vl` | `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b` |
| `bolt` | `nvidia/nvidia/nemotron-3.5-bolt-e4b` |
| `mistral-large-4` | `nvidia/mistralai/mistral-large-4-1t-a52b` |
| `multimodal` | `opencode-go/mimo-v2.6-flash` |

- **Reparto de modelos (16/11/2026, replicado del parte de Linux).** Principal sin cambios: `deepseek-v4.1-flash` con `opencode-go`. Lo multimedia va a `auxiliary.vision` → `opencode-go` + `mimo-v2.6-flash`, y `agent.image_input_mode: auto`; con el auxiliar configurado en explícito, `decide_image_input_mode()` devuelve `text`, así que las imágenes se describen con mimo y deepseek solo recibe texto. El alias anterior, `mimo-v2.5`, devolvía **410 ModelDeprecated**; verificado a mano con `hermes -m multimodal -z "ok" --usage-file`: resuelve a `mimo-v2.6-flash`, 1 llamada, 0 fallos.
- De `mimo-v2.6-*`, solo `flash` y `pro` aceptan audio en `opencode-go`; el flash es el más barato de los que hacen texto+imagen+audio+vídeo. El audio va como bloque `input_audio` con base64 crudo (`format: wav|mp3`): el data URI completo en `data` se ignora en silencio. Y al leer sus respuestas hay que mirar `reasoning`, no solo `content` (con `max_tokens` corto deja `content` vacío).

- Son **10 alias**, los que define `model.aliases` en el `config.yaml` de este equipo (contrastado el 08/11/2026 con el export `HermesSync\windows\alias-modelos.json` de Linux: faltan, sobran y distintos = ninguno). La tabla se audita con `hermes-auditoria-manual.ps1`: si se añade o retira un alias, hay que actualizarla aquí o el auditor sale en rojo.
- El alias `vision` apuntaba a `nvidia/meta/llama-3.2-11b-vision-instruct`, **retirado por NVIDIA** (la API responde `HTTP 410` y el id ya no está en el catálogo de 84 modelos de la cuenta). Desde el 08/11/2026 apunta al VL vigente, `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b`, probado de punta a punta con `hermes -m vision`.
- Los alias `nemotron-super`, `gpt-oss`, `nano-omni` y `glimmer` que listaba esta tabla **ya no están definidos** en este equipo: `/model <alias>` no los resuelve. Si se recuperan, vuelven a la tabla.
- El catálogo de NVIDIA lo filtra el plugin `model-providers` con el whitelist de `~/.config/opencode/opencode.json`; los alias NVIDIA se recomponen con `hermes-nvidia-aliases` en Linux, no aquí.
- Los alias `local-*` apuntan a LM Studio (`http://127.0.0.1:1234`): si el modelo no está descargado, la llamada falla. *(Instantánea 10/10/2026: en Windows solo está `Qwen/Qwen3.8-9B`.)*

### Timeouts del proveedor (stream lento)

`opencode-go` puede tardar en emitir el primer trozo y el vigilante de stream cortaba la respuesta («60 s waiting for the first stream chunk… stream stale watchdog»). Fijado **por proveedor** en `config.yaml` (22/10/2026):

```
providers.opencode-go.stale_timeout_seconds   = 300
providers.opencode-go.request_timeout_seconds = 600
```

Se aplican con `hermes config set <clave> <valor> --force` (el `--force` es necesario: `config set` no conoce las claves anidadas de `providers.*`). La clave se lee en cada llamada (`hermes_cli/timeouts.py`), pero una sesión ya abierta puede tener la caché vieja: reiniciar el gateway.

### Tope de contexto y compactación (22/10/2026)

El aviso `⏳ waiting on … 60s waiting for the first stream chunk` no era del watchdog ni del proveedor: era el **tamaño del envío**. `deepseek-v4.1-flash` declara ventana de 1 M y la compactación estaba al 50 % (`compression.threshold`), o sea a ~500.000 tokens; medido en este equipo: `tokens_before` de **422.000 a 439.000** y compactaciones de **57-119 s**.

Fijado (mismo criterio que Linux; copia previa en `backups\config.yaml.bak-20261022-230339-compression`):

```
compression.threshold_tokens = 100000
compression.protect_last_n   = 10
```

- `threshold_tokens` es un **tope absoluto**: el código aplica el menor entre el porcentaje de la ventana y este valor (`agent/agent_init.py`).
- **60.000 no vale**: el suelo real es el rabo protegido, no el resumen. Con `protect_last_n: 20` ese rabo medía 37.200-39.713 tokens en este equipo; con 10 baja a ~19.000 y el suelo a ~28.000, así que 100.000 deja ~72.000 de trabajo real.
- Entra **al arrancar la sesión**: las abiertas siguen con los valores viejos en memoria.
- Telemetría para comprobarlo: `logs\agent.log`, líneas `context compression … telemetry` (`tokens_before`, `protected_tail_tokens`, `summary_generation_ms`).

### Plugins instalados

En `%LOCALAPPDATA%\hermes\plugins\` hay **6 plugins instalados** *(instantánea 14/12/2026)*: `google`, `hermes-mobile-app-connector`, `qqbot` y `weixin` en `plugins.enabled`, `homeassistant` en `plugins.disabled`, y `model-providers` (el proveedor NVIDIA, que no está en esas listas):

| Plugin | Estado | Qué aporta |
|---|---|---|
| `model-providers\nvidia` | activo | sustituye el perfil del proveedor NVIDIA y filtra su catálogo con el whitelist de OpenCode (ver arriba) |
| `weixin` | activo (v2.0.0) | del catálogo oficial: canal de WeChat/Weixin para el gateway |
| `homeassistant` | **deshabilitado** (10/10/2026) | del catálogo oficial (v2.0.1, pin `ba30cb0cf8`): adaptador de plataforma del gateway (eventos de HA por WebSocket; `cron deliver=homeassistant`) y el toolset `homeassistant` (`ha_list_entities`, `ha_get_state`, `ha_list_services`, `ha_call_service`) |

- Los seis viajan en el ZIP (`plugins\` está en la lista de respaldados).
- `homeassistant` quedó **deshabilitado el 10/10/2026** (`hermes plugins disable homeassistant`; desde entonces `plugins.disabled: [homeassistant]`, y hoy `plugins.enabled` tiene cuatro: `google`, `hermes-mobile-app-connector`, `qqbot` y `weixin` — comprobado el 14/12/2026). Estaba instalado y habilitado pero **sin credenciales** (`HASS_TOKEN` no estaba en el `.env`) y sin ninguna instancia de HA en la red. **No se ha desinstalado**: sigue en `plugins\` para cuando se monte Home Assistant. Para reactivarlo: crear un token de larga duración en HA, ponerlo en `%LOCALAPPDATA%\hermes\.env` (`HASS_TOKEN`, y `HASS_URL` si no es `http://homeassistant.local:8123`) y `hermes plugins enable homeassistant`. El cambio entra **al reiniciar la sesión**.


---

## Parches locales del CLI (Ctrl+Q)

El CLI se parchea en local para que **Ctrl+Q corte la locución sin interrumpir el turno** (Ctrl+C sigue interrumpiendo).

| Pieza | Dónde |
|---|---|
| Parche vivo | `D:\HermesSync\windows\parches\ctrl-q-corta-audio.patch` |
| Parches históricos por commit | `D:\HermesSync\windows\parches\ctrl-q-<commit>.patch` |
| Commit de referencia | `D:\Linux\Config\Hermes-Win\commit-parche.txt` → **`e84079c395`** (16/12/2026) |

**Los cinco ficheros que toca** (v1.0.3, v1.0.4 y v1.0.5): `hermes_cli/cli_tui_mixin.py` (método `_tui_cut_tts` y sus dos llamadas), `speech/voice/mode.py` (latch `_playback_interrupted`), `apps/desktop/src/lib/voice-playback.ts`, su `voice-playback.test.ts` y `apps/desktop/src/lib/voice-direct-speech.ts` — este último solo desde v1.0.3, que es donde vive `openClientDirectSpeechSession`; en ≤1.0.2 estaba en `voice-playback.ts`. En v1.0.4 y v1.0.5 son 108 altas / 26 bajas (incluye `playPrerendered` → `true`, 18:14).

- **Hay dos copias y no se sincronizan solas.** La que vale es la del canal (`D:\HermesSync\windows\parches\`): es la que usa `instalar-desde-cero.ps1` y la que audita `hermes-auditoria-manual.ps1`. La de `D:\Linux\Config\Hermes-Win\parches\` solo la lee `aplicar-ajustes-linux.ps1`, y se quedó parada en el 18/10/2026 hasta el 17/11/2026. Al regenerar, escribir en **las dos** (mismo md5) y actualizar los dos `commit-parche.txt`. Sincronizadas el 15/12/2026 al adoptar el parche de v1.0.4 (sha256 `1309c4cc…` en ambas; el mismo que Linux dejó en el canal como `ctrl-q-3158e0779a.patch`). Tras el update a v1.0.5 (16/12/2026) siguen idénticas (mismo sha256 `1309c4cc…`), con el histórico `ctrl-q-e84079c395.patch` en el canal y en el esquema.
- **Sin `.bak` acumulados ni stashes en el repo (limpieza del 15/12/2026).** Al adoptar un parche nuevo no se guardan copias `.bak` del vivo: lo que vale es el archivo por commit (`ctrl-q-<commit>.patch`) y, si el autostash del update aporta algo, un `ctrl-q-corta-audio-autostash-<fecha>.patch`; luego se suelta el stash (`git stash drop`) para que el repo no acumule basura. El 15/12 se limpiaron los `.bak` de `parches\` y de los manuales, los stashes viejos y los temporales `ctrl-q-antes-*.patch`/`hermes-update-status.*`.
- **El autostash del `hermes update` no siempre se restaura.** Tercera vez el 13/12/2026: el actualizador aplicó y verificó el parche sobre `750c82d8c6` a las 19:26:19 y el `checkout` a `0d1146454c` de las 19:26:29 (lo completó la app) dejó el árbol limpio, con el parche en `stash@{0}` (`hermes-update-autostash-20261213-182618`). Un «OK» del paso 5b no vale como estado final: se comprueba `git status` + `git diff --stat` después de todo, y si el árbol está limpio se reaplica el parche del commit. **Cuarta vez, 15/12/2026 (v1.0.3 → v1.0.4):** el update lo lanzó la app de escritorio con `--keep-stash` (16:56-17:06); el stash (`hermes-update-autostash-20261215-160021`) quedó igual al canónico de 1.0.3 y el árbol limpio. Se reaplicó el parche re-portado de 1.0.4 (`ctrl-q-3158e0779a.patch`, que Linux ya había publicado) sobre los 4 ficheros de código limpios; `voice-playback.test.ts` hubo que adaptarlo a mano (dos aserciones: el barge y el test nuevo de talk-over, que espera `false` tras `stopVoicePlayback()` y con el parche da `true`). Test: `pnpm vitest run src/lib/voice-playback.test.ts src/lib/voice-direct-speech.test.ts --project ui` con node/pnpm de `tools\` (18/18).

- El parche **solo aplica en el commit con el que se hizo**; `instalar-desde-cero.ps1` lo detecta y fija el commit si el upstream movió esos ficheros.
- Tras un `hermes update`, comprobar que sigue describiendo el árbol y regenerarlo (procedimiento en «Actualizar Hermes» de este documento).
- Si no aplica limpio, **no forzarlo**: anotarlo en `NOTA-PARA-LINUX.md` y reconciliar desde Linux.

---

## Herramientas propias y atajos

| Pieza | Qué hace |
|---|---|
| `backup-hermes.ps1` (+ atajos `backup-hermes.cmd` en cmd/PowerShell y `hermes-backup` en git-bash/zsh) | Respaldo del esquema: ZIP + `sesion-hermes\` + copia saneada + réplica en `F:` + copia publicada |
| `backup-completo-win.ps1` (atajo `hermes-backup-completo`) | **«Haz un backup» de principio a fin**: backup + verificación del paquete + auditoría previa sin espejo + espejo en Obsidian + auditoría final, con código de salida 0/1 |
| `sync-hermes.ps1` | El mismo backup en modo silencioso; es lo que corre la tarea de 30 min |
| `check-setup-win.ps1` | Verificación previa; si falla, el backup **aborta** |
| `restaurar-hermes.ps1` / `bootstrap-hermes.ps1` | Restauración desde ZIP / atajo de restauración |
| `instalar-desde-cero.ps1` | Instalación completa en un equipo recién instalado (8 pasos) |
| `registrar-tareas.ps1` | Registra las tareas programadas y los lanzadores de la carpeta Inicio |
| `lanzar-oculto.vbs` + `backup-tarea.cmd` | Lanzadores sin ventana de las tareas |
| `hook-backup-hermes.sh` → `agent-hooks\backup-hermes.sh` | Hook de shell aprobado para `on_session_end`: regenera el backup al cerrar sesión |
| `gateway-service\hermes-ready-notify.ps1` (+ `arranque-ready-notify.vbs`) | Aviso por Telegram cuando el gateway queda listo; log en `logs\ready-notify.log` |
| `dual-boot\` | Motor local del dual boot (`hermes-dual-sync.ps1`, `copiar-state.py`, `publicar.cmd`, `lanzar-oculto.vbs`, `update-hermes-arranque.ps1` + `.cmd`) |
| `hooks\encargos-windows\` | Hook de gateway que ejecuta los encargos de Linux |
| `extras\bin\` | Scripts propios de voz (`hermes-kokoro-tts.py`, `hermes-whisper-stt.py`, `hermes-voz.py`, `hvoz`, `hvoz.cmd`): se copian al respaldo canónico, a la copia saneada de dotfiles y a la copia publicada (`esquema-windows\extras\bin`) |
| `hermes-auditoria-manual.ps1` | **Auditoría del manual**: lo contrasta con la configuración viva (inventario, tareas, alias, voz, plugins, skills, hooks, cron, parche, copias, espejo y credenciales) |
| `verificar-voz-teclas.ps1` | **Comprobación obligatoria tras cada actualización**: que Ctrl+C corte la locución sin dejar de interrumpir, que Ctrl+Q solo la corte y que un corte deliberado no repita el audio (latch en Python + stop del escritorio + bundle recompilado). Siete comprobaciones: localiza `openClientDirectSpeechSession` en `voice-direct-speech.ts` o en `voice-playback.ts` (según la versión), conoce las dos formas del minificado (≤1.0.2 con `void 0`/`settle` y ≥1.0.3 con `track(()=>v(done))`) y revisa **los dos** bundles, el de `dist\assets` y el de `release\win-unpacked\...\app.asar.unpacked\dist\assets`. rc 0 = todo. Lo ejecuta `update-hermes-arranque.ps1` (paso 5b) y `aplicar-ajustes-linux.ps1` |
| `vigilar-gpu.ps1` | **Vigía de GPU**: registra cada 15 s temperatura, potencia, clocks, VRAM y motivos de *throttling* en `%LOCALAPPDATA%\hermes\diagnostico\gpu-AAAAMMDD.csv`, y marca los instantes en que aparece un volcado nuevo en `LiveKernelReports` (ver §7) |
| Atajos en `%USERPROFILE%\.local\bin` | `hermes-backup`, `hermes-backup-completo`, `hermes-auditoria-win`, `hvoz`, `ocv` / `ocv-local` / `ocv-cloud` / `ocv-status`, `timeline-completo`, `hw_query` |

### Auditoría del manual: `hermes-auditoria-manual`

Es el gemelo de `hermes-auditoria-manual.py` de Linux: contrasta este documento y `SISTEMA-WINDOWS.md` con la configuración **viva**. Se pasa antes de dar por bueno un cambio del esquema.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Linux\Config\Hermes-Win\hermes-auditoria-manual.ps1
hermes-auditoria-win          # el mismo atajo, desde cualquier carpeta
```

- Salida `SIN DESFASES (N comprobaciones)` y código 0; si hay desfases, los lista y sale con 1. `-Json` para máquinas.
- Qué comprueba: inventario del esquema (que todo lo que hay esté citado), tareas programadas (y su último resultado), alias de modelo, voz, plugins (recuento literal y nombre de cada carpeta), skills propias, hooks, cron (recuento literal, nombre e id de cada trabajo y estado de los deshabilitados), parche del CLI, rutas citadas que deben existir, `documentos\`, las copias (canónica, réplica en `F:` y publicada), el espejo de Obsidian, la frontera de credenciales y, en la sección 16, versión, commit, etiqueta, Node, Python y memorias con `Literal`.
- ⚠️ Este `.ps1` va en **UTF-8 con BOM**: PowerShell 5.1 lo leería en ANSI sin BOM y los emojis de las rutas del vault romperían el parser (la misma trampa que en los encargos).
- ⚠️ **La función `Citado` daba falsos positivos (corregido el 13/12/2026).** Convertía cualquier comodín en regex, y las negritas de markdown (`**texto**`) generaban `^.*$`, que casa con todo: daba por citado cualquier nombre, incluso el commit de `commit-parche.txt` que decía `0d1146454c` mientras el manual citaba `ae2a81ccc0`. Ahora los commits (7-40 hex) se exigen **literales** y los comodines sin letras ni dígitos se descartan. Si alguien vuelve a tocarla, la prueba de humo es escribir un commit inventado en `commit-parche.txt` y ver que la auditoría **falla**.

---

## Skills propias

- **22 skills** en `skills\autonomous-ai-agents\` *(14/12/2026)*: 16 `hermes-*` — `hermes-agent`, `hermes-actualizacion` y `hermes-actualizaciones` (duplicadas: pendiente consolidar), `hermes-auditoria-sesiones`, `hermes-aviso-apagado-windows`, `hermes-backup-restore`, `hermes-backup-windows`, `hermes-cambio-de-modelo`, `hermes-diagnostico-arranque`, `hermes-dual-boot-sync`, `hermes-gateway-startup-alert`, `hermes-modelos-viables`, `hermes-perfil-real-navegador`, `hermes-verificar-canales`, `hermes-voz-kokoro-windows`, `hermes-voz-local-gpu` — y 6 más de orquestación y equipo (`claude-code`, `codex`, `computer-use`, `opencode`, `opencode-windows-puerto-servicio`, `strata-hermes-local`). `modelos-locales-dimensionado` está en `skills\.archive\` desde el 14/12/2026: sigue en disco pero **no se carga**.
- Es el **mismo repertorio que en Linux**: viajan en el ZIP y, además, por el estado compartido del dual boot (`estado\skills\`), así que las dos partes trabajan con las mismas.
- **No se espejan al vault de Obsidian** (a diferencia de los manuales): viven en `skills\` y son parte del respaldo.

---

## Inventario del equipo

`SISTEMA-WINDOWS.md` (esta misma carpeta) es el **inventario del equipo visto desde Windows**: CPU, RAM, GPU, sistema, discos y letras, el espejo LDM, el estado compartido, la configuración viva de Hermes, las herramientas instaladas, las incidencias y las recomendaciones.

- **Captura vigente: 10/10/2026.** Se regenera con los comandos de su anexo 8.
- Es el gemelo de `SISTEMA-CACHYOS.md` (el que mira desde Linux); entre los dos se cubre el equipo completo sin depender del sistema en el que estés.
- **No viaja en el ZIP** (es documentación de referencia, no una pieza de la restauración), pero **sí** en la copia saneada de dotfiles y en el vault de Obsidian (carpeta `Hermes-win`).

---

## Documentación de configuración (documentos/)

`Hermes-Win\documentos\` guarda una **copia de respaldo** de los markdown de configuración del esquema: `AGENTS-WIN.md`, `SISTEMA-WINDOWS.md` y `SOUL.md`.

- **Es copia, no original**: el original de cada documento sigue en su ruta de siempre (`AGENTS-WIN.md` y `SISTEMA-WINDOWS.md` en la raíz del esquema; `SOUL.md` en `%LOCALAPPDATA%\hermes\`).
- La regenera `backup-hermes.ps1` en cada pasada (y por tanto `sync-hermes.ps1`, cada 30 min): no hay que copiar nada a mano. **Nunca se edita ahí.**
- **Sí viaja a la copia saneada de dotfiles** (como el resto del árbol); **no** va en el ZIP.
- Lectura cómoda: el espejo del vault de Obsidian, carpeta **`Hermes-win`** (tres notas + índice `💻 README.md`). Lo refresca **automáticamente** `backup-completo-win.ps1` (paso 4, solo si la auditoría previa del paso 3 está en verde) a partir de estos mismos ficheros, en LF y sin BOM; `hermes-auditoria-manual.ps1` comprueba después que no queden desfasadas. El procedimiento manual está en la skill `obsidian-espejo-config` (lado Linux).

---

## Reglas que NO se deben romper

1. Credenciales **sí** en `Hermes-Win\backups\` y `Hermes-Win\sesion-hermes\` (ACL restringida), **nunca** en `dotfiles\hermes-win\` ni en `dotfiles\hermes\`.
2. `state.db` y `sessions\` no entran en el backup de configuración: el histórico viaja por el esquema dual boot, no por aquí.
3. Nada de copiar el directorio completo de Hermes: la whitelist y punto.
4. No sustituir `state.db` con Hermes en marcha.
5. La copia saneada sin claves, siempre; el commit/push de dotfiles lo hace Antonio a mano.
6. La réplica en la home de Linux respeta la misma frontera: `Config\Hermes-Win` **sí** lleva credenciales (igual que `~/Config/hermes` en Linux) y `dotfiles\hermes-win` **no**, nunca.

> 📁 `%LOCALAPPDATA%\hermes` · `D:\Linux\Config\Hermes-Win` · `D:\Linux\Documentos\dotfiles\hermes-win` · `<F:>\@home\antonio\Config\Hermes-Win` · `<F:>\@home\antonio\Documentos\dotfiles\hermes-win`
