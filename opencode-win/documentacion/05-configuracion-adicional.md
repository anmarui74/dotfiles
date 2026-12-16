# ⚙️ Configuración Adicional (Windows)

Adaptación del manual Linux al setup **Windows** de OpenCode (config activa en `C:\Users\anmarui74\.config\opencode\`).

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Utilidades | 10/09/2026 · rev. 13/12/2026 | Antonio |

> AGENTS.md, variables de entorno, sincronización, Programador de tareas y scripts

---

## 📓 Índice

1. [AGENTS.md (reglas de comportamiento)](#agentsmd)
2. [Archivo `.env` (variables de entorno)](#env)
3. [Script de sincronización](#sync-opencodeps1)
4. [Tareas programadas (en vez de systemd)](#tareas-programadas)
5. [Scripts de utilidad](#scripts-de-utilidad)
6. [Prompts personalizados](#prompts-personalizados)
7. [Estructura de directorios](#estructura-de-directorios)

---

## AGENTS.md

### Archivo: `C:\Users\anmarui74\.config\opencode\AGENTS.md`

Es el archivo de **instrucciones del sistema** que OpenCode carga **automáticamente** al inicio de cada sesión (no hace falta declararlo en la clave `instructions` de los perfiles). Contiene **todas las reglas de comportamiento** que el modelo debe seguir.

### Secciones principales

#### 👤 Identidad del usuario

```
- Se llama Antonio
- Vive en Pechina (Almería, España)
```

#### 🌐 Reglas de idioma y formato

```
- Responde SIEMPRE en español
- Español de España (no latinoamericano)
- Fecha: dd/mm/aaaa
- Hora: formato 24h (14:30, no 2:30pm)
- Decimales: coma (3,14 no 3.14)
- Moneda: euros (€)
- Sistema métrico: km/h, °C, mm, km
```

#### 😊 Uso de emojis

```
- SÍ usamos emoji en pantalla (✈️ 🌤️ 😊)
- "Mi locucionero filtra estos iconos automáticamente antes del TTS"
```

El `locucionero` es un filtro que elimina los emojis del texto antes de pasarlo a edge-tts, para que no los lea en voz alta.

#### 🌤️ Consultar el tiempo

```
- Usar la API oficial de AEMET OpenData (predeterminada), municipio de Pechina (04074)
- AEMET_API_KEY en C:\Users\anmarui74\.config\opencode\.env
- Datos en ISO-8859-15: decodificar con Python o Git Bash
- Respaldo si AEMET falla: https://wttr.in/Pechina?format=j1&m&lang=es
```

#### 💻 Consultar hardware

```
- Windows: cmdlets CIM/PS nativos (Get-CimInstance Win32_Processor, Win32_VideoController...)
- O el script scripts\hardware-query.ps1 (función hw_query del perfil)
- NO existe data\hardware\index.json en Windows (es del setup Linux)
```

#### 🔧 Uso de herramientas

```
- USA LA HERRAMIENTA directamente
- NO describas lo que harías — hazlo
- NO digas "voy a leer" sin llamar a la herramienta
```

#### 🛠️ Elevación de privilegios

```
- No existen sudo ni pkexec en Windows
- Elevación por UAC: Start-Process ... -Verb RunAs (agente) o "Ejecutar como administrador" (Antonio)
- El instalador se auto-eleva si no tiene privilegios
```

> ⚠️ **No aplica en Windows:** no hay sudo ni pkexec. La elevación de privilegios se hace por **UAC**: el instalador `instalar-opencode-win.ps1` se auto-eleva a administrador con `Start-Process -Verb RunAs`.

#### 🔄 Sincronización con Config/opencode-win

```
- C:\Users\anmarui74\.config\opencode\ es la configuración ACTIVA
- D:\Linux\Config\opencode-win\ es la copia de SEGURIDAD / origen de instalación
- Al modificar algo: copiar a D:\Linux\Config\opencode-win\config\
- Actualizar scripts de instalación si es necesario
- Ejecutar backup para regenerar la copia de seguridad
```

#### 💾 Persistencia y recuperación

```
- Las variables de entorno se cargan a nivel de usuario (no con `set -a; source`)
- start-lmstudio.ps1 verifica todo tras reinicio
- Backups del grafo de memoria en D:\Linux\Config\opencode-win\data\memory\
- Los backups se conservan según política de retención
```

#### 📋 Checklist antes de responder

```
- ¿Respuesta en español?
- ¿Fecha/hora en formato España?
- ¿Decimales con coma?
- Si pregunta por el tiempo: ¿he usado AEMET (o wttr.in de respaldo)?
- ¿He usado la herramienta directamente?
```

---

## `.env`

**Archivo:** `C:\Users\anmarui74\.config\opencode\.env` (se despliega con el instalador y se respalda en `D:\Linux\Config\opencode-win\config\.env`).

En Windows **no se carga automáticamente**: la sesión lo lee con el helper de AGENTS.md (`Get-Content ... | ForEach-Object { Set-Item "Env:$($matches[1])" ... }`) o el programa concreto lee la variable de su entorno. En Windows no existe `set -a; source ...; set +a` (es de Bash).

### Variables relevantes

| Variable | Valor / uso |
|----------|-------------|
| `AEMET_API_KEY` | Clave de AEMET OpenData (predicción del tiempo de Pechina, 04074) |
| `MEMORY_FILE_PATH` | `C:\Users\anmarui74\.config\opencode\data\memory\memory.jsonl` — la inyecta el perfil JSON en el MCP `memory` |
| `MEMORY_DATA_DIR` | `C:\Users\anmarui74\.config\opencode\data\memory` |
| `PROXY_PORT` / `PROXY_HOST` | `4001` / `127.0.0.1` (proxy `lmstudio-proxy.py`) |
| `LMSTUDIO_UPSTREAM` | `http://127.0.0.1:1234` (upstream del proxy) |
| `ENABLE_METRICS` | `true` — métricas de tokens/s (valor por defecto del proxy) |
| `METRICS_EXPORT_PATH` | `data\metrics.json` (por defecto, junto al script) |
| `KOKORO_TTS_PORT` | `4210` (servidor TTS; si no se define, 4210) |
| `LOG_RETENTION_DAYS` | `30` (retención de backups del grafo) |

> 📍 `MEMORY_FILE_PATH` del MCP `memory` está fijada en los perfiles JSON (`opencode.jsonc` y `opencode-local.json`) con ruta Windows; el `.env` conserva además variables heredadas del setup Linux (rutas `/home/antonio/...`) que **no aplican** en Windows.

---

## `sync-opencode.ps1`

En Windows el script equivalente es `D:\Linux\Config\opencode-win\scripts\sync-opencode.ps1`, que sincroniza la config activa (`C:\Users\anmarui74\.config\opencode\`) con el respaldo (`D:\Linux\Config\opencode-win\`), **espeja los manuales al vault de Obsidian** (aplica y comprueba) y copia el perfil de PowerShell. Además, `scripts\backup-completo.ps1` es el **orquestador del flujo completo** (ver «Flujo de backup» más abajo) y `scripts\backup-opencode.ps1` hace el copiado (grafo, `auth.json`, dotfiles y `F:`).

### 🔁 Flujo de backup (un solo comando)

```powershell
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\backup-completo.ps1
```

Port de `~/Config/opencode/backup-completo.sh`. Pasos que ejecuta, en orden (aborta si uno falla):

| # | Paso | Script |
|---|------|--------|
| 1 | Verifica el setup: sintaxis y `PSScriptAnalyzer` del instalador, estructura, cobertura de ficheros activos, scripts y comandos | `check-setup-completo.ps1` |
| 2 | Verifica que los manuales Markdown reflejen la configuración real: cadenas fijas (modelos, agentes, whitelist, MCPs, LSP, deps) **y** auditoría profunda (versiones de herramientas, **todos** los modelos NVIDIA declarados, límites de contexto, compactación, `tool_output` y estado de las tareas) | `check-documentacion.ps1` + `auditar-configuracion.ps1` |
| 3 | Copia grafo de memoria (con fecha + copia viva) + `auth.json` + retención 30 días, sincroniza config, espeja Obsidian y publica dotfiles + `F:` | `backup-opencode.ps1 -SinDocs` |
| 4 | Verifica hash a hash que el respaldo es idéntico a la config activa | `check-setup-completo.ps1 -CompararActivo` |
| 5 | Comprueba el espejo de Obsidian (bloqueante) | `sync-obsidian.ps1 -Check` |
| 6 | Auditoría final: estructura, secretos en dotfiles, grafo, credenciales y tarea programada | función interna |

**Parámetros:** `-SinDocs` (omite los manuales) · `-EstrictoDocumentacion` (aborta si un manual está desfasado) · `-SinEspejo` (omite el vault) · `-SinF` (no publica en `F:`) · `-RetentionDays`.

**Log y protección:** escribe con fecha/hora en `data\backup-completo.log`, usa el lock `data\backup-completo.lock` (evita dos ejecuciones simultáneas) y devuelve **0 = correcto · 1 = abortado · 2 = terminado con avisos**.

> ⚠️ Los desfases de documentación se **informan** y quedan en `data\documentacion-check.log`; con `-EstrictoDocumentacion` el backup **aborta** hasta que se corrijan. Se puede omitir la comprobación con `-SinDocs`.

### ¿Qué hace el instalador en Windows?

El instalador `D:\Linux\Config\opencode-win\instalar-opencode-win.ps1` despliega todo desde las subcarpetas `config\` y `perfil\`:

1. Copia los archivos de `config\` (`opencode.jsonc`, `opencode-local.json`, `opencode-cloud.json`, `tui.json`, `cli.json`, `AGENTS.md`, `README.md`, `package.json`, `package-lock.json`, `prompts\`, `lmstudio-proxy.py`, `start-lmstudio.ps1`, `.env`, `.gitignore`, `voice\`, `opencode-voice-modified\`, `plugins\`, `scripts\`) a `C:\Users\anmarui74\.config\opencode\`
2. Copia `data\memory\memory.jsonl` (grafo) y las credenciales `auth.json` a `.local\share\opencode\`
3. Ejecuta `npm install` en la carpeta de config (dependencias de los plugins V2)
4. Copia `perfil\Microsoft.PowerShell_profile.ps1` al perfil de PowerShell de usuario
5. Copia los lanzadores `bin\*.cmd` y sus dependencias (Hermes) a `.local\bin` y añade la carpeta al `PATH`
6. Crea las tareas programadas (backup diario + whitelist NVIDIA) si se pasa `-WithTasks`

> ⚠️ **Consejo:** al hacer una copia de seguridad manual de la config, conviene pausar las tareas programadas del Programador de tareas para evitar que copien archivos a mitad de proceso (equivalente al `systemctl --user stop opencode-sync.timer` de Linux).

---

## Tareas programadas

### En vez de servicios systemd

En Linux la automatización se hacía con servicios y timers de **systemd** (`init-opencode.service`, `opencode-sync.timer`, `check-timeline-fix.timer`, `check-nvidia-whitelist.timer`). **En Windows no hay systemd**: el equivalente es el **Programador de tareas** (`Register-ScheduledTask` / `schtasks`).

### `init-opencode` (equivalente a `init-opencode.service`)

> ⚠️ **No aplica en Windows.** En Linux existía un servicio systemd `init-opencode.service` (DESHABILITADO) que arrancaba LM Studio + modelo + proxy al iniciar sesión. En Windows **no hay servicio de inicialización**: el stack se arranca automáticamente al ejecutar la función `ocv` del perfil de PowerShell (llama a `start-lmstudio.ps1`), igual que en Linux.

Para verificar componentes manualmente, usar la función `ocv-status`:

```powershell
ocv-status
```

Esto comprueba:
- Servidor LM Studio (puerto 1234)
- Modelo cargado en VRAM (`lms ps`)
- Proxy local (puerto 4001, endpoint `/health`)

### Backup programado (tarea `OpenCode-Backup`)

El instalador `instalar-opencode-win.ps1`, si se lanza con `-WithTasks`, crea una **tarea programada diaria** para el backup:

```powershell
$action  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File `"D:\Linux\Config\opencode-win\scripts\backup-completo.ps1`" -EstrictoDocumentacion"
$trigger = New-ScheduledTaskTrigger -Daily -At 20:00
Register-ScheduledTask -TaskName "OpenCode-Backup" -Action $action -Trigger $trigger -Force
```

> ⚠️ **Nota:** la tarea apunta al orquestador `backup-completo.ps1`; si no existe, el instalador usa `backup-opencode.ps1` como respaldo. Es el equivalente Windows del `backup-completo.sh` de Linux.
> 🔒 Desde el **13/12/2026** la tarea se ejecuta con **`-EstrictoDocumentacion`**: un desfase entre manuales y configuración (o en la auditoría profunda) **aborta el backup** con código 1 en lugar de solo avisar.

### Verificación automática del whitelist NVIDIA

> ✅ **Implementado en Windows:** el script `scripts\check-nvidia-whitelist.ps1` aplica la misma metodología (HTTP 200 real + tok/s + tool calling), pero **NO elimina nada**: solo informa y sugiere los modelos 410/400 para borrarlos a mano (decisión de portabilidad documentada en la cabecera del script; el original de Linux sí los borraba). El whitelist actual tiene **9 modelos declarados, todos operativos** (actualizado el 16/12/2026: retirado `mistralai/mistral-large-4-1t-a52b` por HTTP 410 Gone y añadido `qwen/qwen4-35b-a3b`) en `opencode.jsonc`. La ejecución automática está registrada como **tarea programada** `OpenCode-Nvidia-Whitelist` (cada 2 semanas, martes 09:00). ⚠️ Esa tarea trae `DisallowStartIfOnBatteries`/`StopIfGoingOnBatteries`, así que **se rechaza con 0x800710E0 si el portátil está con batería**; ejecutarla a mano desde `D:\Linux\Config\opencode-win\scripts\` cuando haga falta.

### Gestión de tareas programadas

```powershell
# Ver tareas
Get-ScheduledTask -TaskName "OpenCode-*"

# Ejecutar manualmente una tarea
Start-ScheduledTask -TaskName "OpenCode-Backup"

# Desactivar / reactivar
Disable-ScheduledTask -TaskName "OpenCode-Backup"
Enable-ScheduledTask  -TaskName "OpenCode-Backup"

# Eliminar
Unregister-ScheduledTask -TaskName "OpenCode-Backup" -Confirm:$false

# Crear una tarea manualmente con schtasks (alternativa)
schtasks /create /tn "OpenCode-Backup" /tr "powershell -NoProfile -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\backup-completo.ps1" /sc daily /st 20:00
```

> 📍 La elevación de privilegios para crear tareas que requieran administrador se hace por **UAC**.

---

## Scripts de utilidad

### `start-lmstudio.ps1`

**Archivo:** `C:\Users\anmarui74\.config\opencode\start-lmstudio.ps1`

Equivalente Windows de `start-lmstudio.sh` de Linux. Es **idempotente**: si el servidor, el modelo o el proxy ya están activos, no los reinicia. Autodetecta las rutas de LM Studio (`lms.exe`) y de Python, por lo que es portable.

```powershell
# Parámetros por defecto
& "$env:USERPROFILE\.config\opencode\start-lmstudio.ps1"
# Modelo, contexto y puerto del proxy configurables
& "$env:USERPROFILE\.config\opencode\start-lmstudio.ps1" -Model qwen3.8-9b -ContextLength 80000 -ProxyPort 4001
```

Qué hace:
1. Comprueba si el servidor LM Studio responde (`lms server status`); si no, lo arranca.
2. Comprueba si el modelo `qwen3.8-9b` está en VRAM (`lms ps`); si no, lo carga con `lms load qwen3.8-9b --gpu max -c 80000 -y`.
3. Arranca el proxy `lmstudio-proxy.py` en el puerto 4001 con `Start-Process ... -WindowStyle Hidden`.

> 📍 Equivale a `nohup ... &` de Linux: en Windows los procesos en segundo plano se lanzan con `Start-Process -WindowStyle Hidden`.

### `lmstudio-proxy.py` (con métricas, 05/09/2026)

**Archivo:** `C:\Users\anmarui74\.config\opencode\lmstudio-proxy.py`

Proxy OpenCode ↔ LM Studio (puerto 4001), solo usa la librería estándar de Python (no requiere `pip install`). Además de reenviar las peticiones:
- **Registra métricas por request** en `data\metrics.json` (definido en `METRICS_EXPORT_PATH`): timestamp, modelo, tokens in/out, tiempo, TTFT y **tokens/s**.
- **Inyecta `stats.tokens_per_second`** en respuestas no-streaming (las streaming estiman tokens con chars/4 porque LM Studio no reporta usage en SSE).

Variables de entorno: `PROXY_HOST`, `PROXY_PORT`, `LMSTUDIO_UPSTREAM`, `METRICS_EXPORT_PATH`, `ENABLE_METRICS`.

### `lmstudio-metrics-server.py` (dashboard, 05/09/2026)

> ⚠️ **No implementado en Windows.** En Linux servía un dashboard web en `http://localhost:4200` con la última velocidad, la media, peticiones totales y el histórico del proxy. En Windows **no está desplegado**. Las métricas del proxy se registran en `data\metrics.json` y se pueden consultar por terminal o con la barra lateral MiMo (ver más abajo).

### Barra lateral MiMo (`antonio.sidebar-mimo`)

Plugin TUI propio (`plugins\antonio.sidebar-mimo\tui.tsx`, auto-descubierto por V2) que pinta la barra lateral de OpenCode. Muestra en el bloque **Context**: tokens usados, % del límite, límite del modelo, **t/s** y coste, además del directorio de trabajo y los ficheros de instrucciones. Funciona para **todos** los providers (local, NVIDIA, cloud).

> ⚠️ El antiguo plugin npm `opencode-throughput` ya **no está instalado**; su función la cubren la barra MiMo y el proxy (puerto 4001).

### `timeline-completo.ps1` (historial de sesiones)

Script `D:\Linux\Config\opencode-win\scripts\timeline-completo.ps1` (y función `timeline-completo` del perfil). Lee el historial **completo** de sesiones directamente de `C:\Users\anmarui74\.local\share\opencode\opencode.db` con el módulo `sqlite3` de Python.

```powershell
timeline-completo                 # historial de la sesión actual
timeline-completo <id_sesión>     # historial de una sesión concreta
timeline-completo -Sesiones       # lista las sesiones recientes
timeline-completo -Buscar "texto" # busca en todas las sesiones
```

> El timeline de la TUI (Ctrl+X G) sigue mostrando solo las últimas ~6 peticiones (límite hardcodeado; PR #26861 sin mergear).

### Servidor TTS persistente (`voice\tts-server.ps1`)

Gestión del servidor Kokoro (ver `03-configuracion-voz.md`):

```powershell
tts-server status    # estado del servidor (voz + providers)
tts-server start     # arrancar (carga el modelo en GPU)
tts-server stop      # parar (libera VRAM)
tts-server restart
```

### Hardware / checks

Scripts PowerShell desplegados en `scripts\`:

| Script | Función |
|--------|---------|
| `hardware-query.ps1` | Consulta de hardware (CPU, GPU, RAM, disco, red). Función `hw_query` del perfil |
| `check-nvidia-whitelist.ps1` | Verifica el whitelist NVIDIA (HTTP 200 + tool calling) |
| `check-setup-completo.ps1` | Verifica la coherencia del setup (sintaxis, `PSScriptAnalyzer`, estructura, cobertura y hash activo/respaldo) |
| `check-documentacion.ps1` | Verifica que los manuales Markdown reflejen la configuración real (modelos, agentes, whitelist, MCPs, LSP, versiones, deps) |
| `auditar-configuracion.ps1` | **Auditoría profunda** que complementa al verificador: versiones reales de OpenCode y de las herramientas, **todos** los modelos NVIDIA declarados, limites/compactación/`tool_output`, y estado de las tareas. `-Nvidia` verifica además el whitelist en vivo. Códigos 0/1/2 |
| `backup-completo.ps1` | **Orquestador del backup completo**: setup + manuales + sync + hash + Obsidian + auditoría final (log, lock y códigos 0/1/2) |
| `backup-opencode.ps1` | Copiado del backup: grafo + `auth.json` + sync + dotfiles + `F:` (lo invoca el orquestador) |
| `sync-opencode.ps1` | Sincroniza la config activa con el respaldo |
| `setup-voz.ps1` | Instala el stack de voz (STT + TTS) |
| `ocv-status.ps1` | Estado de los componentes |
| `sysinfo.ps1` | Volcado completo del sistema para el informe de hardware (ver `09-informe-sistema.md`) |
| `sync-obsidian.ps1` | Espeja los manuales al vault de Obsidian (carpeta `OpenCode-win`), equivalente de `sync-obsidian.sh` en Linux |

---

## Prompts personalizados

### `C:\Users\anmarui74\.config\opencode\prompts\`

```
prompts\
└── read-agents.txt    # "Lee AGENTS.md al inicio de cada sesión"
```

Este prompt se asigna a los agentes `build` y `plan` en el perfil base (`opencode.jsonc`), que los perfiles local y cloud heredan.

> ⚠️ **No aplica en Windows:** el directorio `commands\` (comandos estructurados de metodología de desarrollo) no está desplegado en la config de Windows. Solo existe `prompts\read-agents.txt`.

---

## Estructura de directorios

### `C:\Users\anmarui74\.config\opencode\` (activo)

```
.config\opencode\
├── opencode.jsonc              # Perfil GLOBAL / base común (agente cloud)
├── opencode-local.json         # Perfil LOCAL (LM Studio + agente local, MCPs esenciales)
├── opencode-cloud.json         # Perfil CLOUD (bloquea providers locales)
├── cli.json                    # Config del CLI/TUI (V2): tema, plugins, keybinds
├── tui.json                    # Config V1 residual (sidebar nativo desactivado)
├── .env                        # Variables locales (AEMET_API_KEY, proxy, retención)
├── .gitignore                  # Exclusiones de git
├── AGENTS.md                   # Instrucciones del sistema
├── README.md                   # Índice de la config
├── package.json                # Dependencias npm (@opencode/plugin, @opencode/theme, @opentui/*, solid-js)
├── package-lock.json           # Lock de npm
│
├── start-lmstudio.ps1          # Arranca LM Studio + modelo + proxy (idempotente)
├── lmstudio-proxy.py           # Proxy LM Studio (puerto 4001) + métricas
│
├── voice\                      # Stack de voz (STT + TTS)
│   ├── stt.ps1                 #   STT CLI (ffmpeg + whisper)
│   ├── speak.ps1               #   Locución (Kokoro / edge / sapi)
│   ├── kokoro-tts.py           #   Síntesis Kokoro (modo frío)
│   ├── kokoro-server.py        #   Servidor TTS persistente (puerto 4210)
│   ├── tts-server.ps1          #   Gestión del servidor TTS
│   └── venv\                   #   venv de Python (Kokoro + onnxruntime-gpu)
│
├── opencode-voice-modified\    # Plugin de voz (index.js V1 + tui.js V2 + lib\)
├── plugins\                    # Plugins TUI auto-descubiertos (antonio.sidebar-mimo)
│
├── prompts\
│   └── read-agents.txt
│
├── scripts\                    # Scripts PowerShell (timeline, backup, checks…)
│
└── data\
    ├── memory\
    │   └── memory.jsonl        # Grafo de memoria persistente (MCP memory)
    └── metrics.json            # Métricas de tokens/s del proxy LM Studio
```

### `C:\Users\anmarui74\OneDrive\Documentos\WindowsPowerShell\Microsoft.PowerShell_profile.ps1` (perfil)

Perfil de PowerShell con las funciones **`ocv`** (global), **`ocv-local`** (local), **`ocv-cloud`** (cloud estricto), **`ocv-status`**, **`tts-server`**, **`timeline-completo`** y **`hw_query`**. Es el equivalente Windows del `.zshrc` de Linux.

### `D:\Linux\Config\opencode-win\` (copia de seguridad / origen de instalación)

```
opencode-win\
├── AGENTS.md                        # Copia de respaldo de las reglas
├── README.md
├── instalar-opencode-win.ps1        # Instalador desde cero
│
├── config\                          # 🎯 Config activa a desplegar
│   ├── opencode.jsonc
│   ├── opencode-local.json
│   ├── opencode-cloud.json
│   ├── cli.json
│   ├── tui.json
│   ├── .env
│   ├── .gitignore
│   ├── AGENTS.md
│   ├── README.md
│   ├── package.json
│   ├── package-lock.json
│   ├── start-lmstudio.ps1
│   ├── lmstudio-proxy.py
│   ├── voice\                       # Stack de voz (sin venv)
│   ├── opencode-voice-modified\     # Plugin de voz
│   ├── plugins\                     # Plugins TUI
│   ├── prompts\read-agents.txt
│   └── scripts\                     # Scripts .ps1
│
├── perfil\
│   └── Microsoft.PowerShell_profile.ps1   # Perfil con los lanzadores ocv
│
├── data\
│   ├── hardware\
│   └── memory\                    # Respaldo del grafo de memoria
│
├── scripts\                        # Utilidades PowerShell (backup, sync, checks…)
│
└── documentacion\                  # 📚 Documentación en Markdown (este manual)
```

> 📍 **Diferencia con Linux:** no hay tarballs (`opencode-backup-*.tar.gz`) ni `sesion-opencode/` con un setup embebido por heredocs. El instalador Windows es `instalar-opencode-win.ps1`, que despliega desde `config\` y `perfil\`; `scripts\backup-completo.ps1` regenera y audita la copia de seguridad.

### Política de retención de backups

`scripts\backup-completo.ps1` orquesta el backup y `backup-opencode.ps1` vuelca la config **saneada** (sin `.env`, `auth.json`, `credenciales\` ni `backups\`) a `D:\Linux\Documentos\dotfiles\opencode-win` para poder versionarla en git. Tras el volcado, publica un **espejo** (equivalente a `robocopy /MIR`) tanto del respaldo como de los dotfiles en `F:` (partición Linux montada en Windows), preservando el `.git` del repo de dotfiles. Se puede omitir con el parámetro `-SinF`.

> La poda automática de `LOG_RETENTION_DAYS` (30 días) está implementada en Windows: `backup-opencode.ps1` guarda una copia con fecha del grafo en `data\memory\mcp-memory-backup-*.jsonl` y elimina las de más de 30 días (`-RetentionDays`).
