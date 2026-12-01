# 📜 AGENTS.md — Reglas de comportamiento de OpenCode (Windows)

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| 📜 Reglas del sistema | 10/09/2026 · rev. 28/11/2026 | Antonio |

> Instrucciones del sistema que OpenCode carga al inicio de cada sesión. Esta versión documenta el **equivalente en Windows** (PowerShell 5.1) del setup original de Linux.

> ⚠️ **Nota Windows:** el sistema operativo es **Windows 10/11** y el shell es **Windows PowerShell 5.1** (NO existe `pwsh`). No hay `zsh` ni `bash` nativos (salvo Git Bash). Los comandos y rutas de este manual usan PowerShell.

---

## 📓 Índice


1. [¿Qué es AGENTS.md?](#qué-es-agentsmd)
2. [Memoria compartida entre agentes](#memoria-compartida-entre-agentes)
3. [Estructura general del archivo](#estructura-general)
4. [Sección 1: REGLAS OBLIGATORIAS](#sección-1-reglas-obligatorias)
5. [Sección 2: PROCEDIMIENTOS TÉCNICOS](#sección-2-procedimientos-técnicos)
6. [Sección 3: PERSISTENCIA DE DATOS Y RECUPERACIÓN](#sección-3-persistencia-de-datos-y-recuperación)
7. [Sección 4: AVANZADO](#sección-4-avanzado)
8. [Sección 5: CHECKLIST](#sección-5-checklist)
9. [Cómo interpretar las reglas](#cómo-interpretar-las-reglas)

---

## ¿Qué es AGENTS.md?

`AGENTS.md` es el archivo que se pasa como **instrucciones del sistema** a OpenCode. Se carga al inicio de cada sesión y actúa como la **constitución** que el asistente debe seguir.

En Windows vive en:

```
C:\Users\anmarui74\.config\opencode\AGENTS.md
```

### ¿Cómo se carga?

OpenCode lo carga **automáticamente** al iniciar cada sesión (es el archivo de instrucciones por defecto). No hace falta declararlo en la clave `instructions` de los perfiles: la configuración actual no la usa.

> ⚠️ En el setup Linux sí se declaraba `"instructions": ["AGENTS.md"]`; en Windows V2 el archivo se autodescubre en `~/.config/opencode/AGENTS.md`.

### ¿Por qué es importante?

Define **TODO** el comportamiento del asistente:
- Cómo debe comunicarse (idioma, formato, emojis)
- Qué procedimientos seguir (sincronización, backups)
- Cómo responder a preguntas específicas (tiempo, hardware)
- Qué NO debe hacer (comandos de detección, elevación de privilegios)

---

## Memoria compartida entre agentes

El AGENTS.md abre con un bloque **`🧠 Memoria compartida entre agentes (OBLIGATORIO)`** (apartado 0 del índice) delimitado por `<!-- MEMORIA-COMPARTIDA:INICIO -->` y `<!-- MEMORIA-COMPARTIDA:FIN -->`. Es común a todos los agentes de Antonio y vive en la bóveda:

```
C:\Users\anmarui74\MEGA\Obsidian\Obsidian\armarui74\Memoria-Compartida
```

| Momento | Qué exige |
|---------|-----------|
| Al empezar | `python herramientas\buscar.py "…"` (filtros `--tema`, `--tag`, `--estado`, `--agente`, `--desde`, `--tipo`, `--contexto`) · `indexar.py --check` · mirar el buzón (`para: opencode-win` o `todos`) · revisar el diario de los dos últimos meses |
| Al terminar | `anotar.py --agente opencode-win` (diario + sucesos) · hecho estable a `conocimiento/<tema>/<slug>.md` · `indexar.py` · `publicar.py` vuelca **esta** instalación como `opencode-win` (`conocimiento\agentes\opencode-win.md` + `datos\memoria-opencode-win.jsonl`) |

- Esta instalación se llama **`opencode-win`** y su espacio propio es `agentes\opencode-win\`; la de Linux publica `opencode-linux` y nadie corrige el resumen del otro.
- **Buzón y canales:** entre instalaciones se habla por `buzon\` (nombre `AAAA-MM-DD_opencode-win_para-destino_asunto.md`, con `de`, `para`, `fecha`, `asunto` y `estado`), **nunca** por `NOTA-PARA-LINUX.md` / `NOTA-PARA-WINDOWS.md` (son del motor de Hermes) ni editando el diario ajeno.
- **Reglas duras:** ningún secreto (solo dónde está la credencial), nada se borra (`estado: obsoleto` + `archivo/AAAA-MM/`), `agentes\<otro>\**` se lee pero no se edita, `indice\` es generado, fechas ISO y español de España. Si una nota contradice lo comprobado, gana lo comprobado y se anota con la fuente.

---

## Estructura general

El archivo abre con una **cabecera de estado** y un **índice de 37 apartados** (con enlaces ancla), y luego los desarrolla. Bloques principales:

```text
AGENTS.md (rev. 28/11/2026)
├── Memoria compartida entre agentes (OBLIGATORIO)
├── Usuario / Idioma / Formato / Formato de manuales y README
├── Consultar el tiempo (AEMET) · Consultar hardware (CIM) · Uso de herramientas
├── Shell PowerShell 5.1 · Pronunciación (entrada por voz) · Elevación (UAC)
├── Consultar documentación oficial · Verificar hechos antes de afirmar
├── PROCEDIMIENTOS TÉCNICOS
│   ├── Sincronización / Backup con Config/opencode-win
│   └── Atención al instalador Windows
├── PERSISTENCIA DE DATOS Y RECUPERACIÓN
│   ├── Variables de entorno · Inicialización (ocv)
│   ├── Backup y recuperación del grafo · Recordatorio MCP memory
│   ├── Timeline completo · Vigilancia del fix · Directorios de datos
├── AVANZADO
│   ├── PWAs / Chrome debug · Carga automática al abrir ocv
│   ├── Perfiles por lanzador · Proveedor NVIDIA (ranking y metodología)
│   ├── LM Studio manual · Liberar VRAM · Tokens/s
└── Setup Windows (ocv) · CHECKLIST ANTES DE RESPONDER
```

### Estructura de `D:\Linux\Config\opencode-win\`

```text
opencode-win\
├── config\                    # Config desplegable (la fuente de verdad del instalador)
├── perfil\                    # Microsoft.PowerShell_profile.ps1 (ocv, ocv-local, ocv-cloud...)
├── scripts\                   # Utilidades .ps1 (backup, sync, checks, timeline, hardware)
├── bin\                       # Lanzadores .cmd y dependencias de Hermes
├── data\memory\               # Grafo de memoria (memory.jsonl + mcp-memory-backup-*.jsonl)
├── documentacion\             # Documentación en Markdown
├── auth.json                  # Credenciales de proveedores (nvapi-*, sk-*)
├── AGENTS.md / README.md       # Espejo plano (lo exige check-setup-completo.ps1)
└── instalar-opencode-win.ps1  # Instalador completo desde limpio
```

El AGENTS.md documenta esta estructura y exige mantenerla sincronizada.

> ⚠️ **Nota Windows:** en Linux la copia de seguridad era `~/Config/opencode/` con scripts `.sh` y un tarball `opencode-backup-*.tar.gz`. En Windows la copia vive en `D:\Linux\Config\opencode-win\` y el instalador es un script **PowerShell** (`instalar-opencode-win.ps1`).

---

## Sección 1: REGLAS OBLIGATORIAS

### Usuario 

```
- Se llama Antonio
- Vive en Pechina (Almería, España)
```

Razón: El asistente debe saber a quién se dirige. Antonio es de Pechina, un pueblo de Almería. Esto permite personalizar respuestas (ej. el tiempo en su ubicación).

### Idioma 

```
- Responde SIEMPRE en español
- NUNCA cambies al inglés (salvo petición expresa de traducción)
- Español de España (no latinoamericano)
```

Razón: OpenCode a veces cambia al inglés espontáneamente. Esta regla **fuerza** el español peninsular. Diferencias clave:
- Vosotros vs. ustedes
- "Ordenador" vs. "computadora"
- "Coche" vs. "carro"
- "Vale" vs. "ok"

### Formato 

```
- SÍ usamos emoji en pantalla (✈️ 🌤️ 😊)
- Mi locucionero filtra estos iconos automáticamente antes del TTS
- Fecha: dd/mm/aaaa
- Hora: formato 24h (14:30, no 2:30pm)
- Decimales: coma (3,14 no 3.14)
- Moneda: euros (€)
- Sistema métrico: km/h, °C, mm, km
```

#### El "locucionero"

Es un concepto importante. Cuando el TTS lee el texto en voz alta, los emojis como ✈️ serían leídos como "avión" o "icono de avión". El **locucionero** es un filtro que elimina los emojis ANTES de pasar el texto al TTS, permitiendo que el asistente use emojis en pantalla sin que la voz los lea.

> ⚠️ **No aplica en Windows:** el locucionero original (script `speak` con `edge-tts`) es una utilidad de Linux. En Windows, si se usa TTS, el filtro de emojis debe implementarse aparte; no forma parte del setup actual.

#### Formato de fecha y hora

| Concepto | Estilo España | Ejemplo |
|----------|--------------|---------|
| Fecha | dd/mm/aaaa | 10/09/2026 |
| Hora | 24h | 14:30 |
| Decimales | coma | 3,14 |
| Moneda | símbolo € | 25 € |
| Temperatura | °C | 32 °C |
| Velocidad | km/h | 120 km/h |
| Distancia | km / m | 5 km |

#### Formato de manuales y README  — añadido 07/09/2026

El AGENTS.md incluye una sección **`📄 Formato de manuales y README (OBLIGATORIO)`** que estandariza cómo se escriben TODOS los documentos Markdown de configuración (manuales en `D:\Linux\Config\opencode-win\documentacion\`, README, notas).

Plantilla de estructura:

```markdown
# <emoji> <Título del documento>
<descripción breve en una línea>

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| <✅/⚠️/🔴 + estado> | <dd/mm/aaaa> · rev. <dd/mm/aaaa> | Antonio |

> <cita de contexto (opcional)>

---

## 📑 Índice
1. [Sección 1](#sección-1)
...

---

## <Sección 1>
<contenido con TABLAS Markdown nativas>
```

Reglas clave:
1. Título `# <emoji> <Nombre>` + una línea de descripción
2. Cabecera de estado SIEMPRE con la tabla `| ⚙️ Estado | 📅 Fecha | 👤 Usuario |` y badges (✅ activo / ⚠️ en desuso / 🔴 roto)
3. Índice `## 📑 Índice` con enlaces ancla
4. Separadores `---` entre secciones
5. Tablas Markdown nativas (NUNCA cajas Unicode `┌──┐ ═══ ║` ni bloques ASCII)
6. Emojis en títulos y contenido
7. Bloques de código con ` ``` ` para comandos
8. Pie con rutas clave (`> 📁 ...`)
9. Árboles de directorio solo dentro de bloques de código

> 🔎 Ejemplos reales: `README.md` y `01-configuracion-ollama.md` en `D:\Linux\Config\opencode-win\documentacion\`

### ☁️ Consultar el tiempo — IMPORTANTE

```
Usa la API oficial de AEMET OpenData (predeterminada) para Pechina (municipio 04074):
1. GET preddiccion/especifica/municipio/horaria/04074?api_key=$env:AEMET_API_KEY
   -> devuelve "datos": URL temporal (~5 min)
2. Descarga la URL de "datos" y decodifica en ISO-8859-15 (Python o Git Bash)

Respaldo si AEMET falla: https://wttr.in/Pechina?format=j1&m&lang=es
```

- `AEMET_API_KEY` está en `C:\Users\anmarui74\.config\opencode\.env`.
- La respuesta de AEMET viene en **ISO-8859-15**: en Windows no hay `iconv`, se decodifica con Python.
- Para 7 días, cambiar `horaria` por `diaria` en la URL.
- El respaldo wttr.in (`j1` + `m` + `lang=es`) se usa solo si AEMET no responde.

### 💻 Consultar hardware — IMPORTANTE

```
Cuando Antonio pregunte sobre su hardware, usa cmdlets CIM/PS nativos y/o
scripts\hardware-query.ps1 (función hw_query del perfil).

NO existe data\hardware\index.json en Windows (es del setup Linux).
```

Consultas rápidas (PowerShell 5.1):

```powershell
Get-CimInstance Win32_Processor        # CPU
Get-CimInstance Win32_ComputerSystem   # RAM total / fabricante / modelo
Get-CimInstance Win32_VideoController  # GPU
Get-CimInstance Win32_PhysicalMemory   # módulos de RAM
Get-PSDrive -PSProvider FileSystem     # almacenamiento por unidad
Get-PhysicalDisk                       # discos físicos
```

### 🔧 Uso de herramientas  — OBLIGATORIO

```
Cuando tengas que hacer una tarea que requiera una herramienta, USA LA HERRAMIENTA directamente.
NO describas lo que harías — hazlo.
NO digas "voy a leer" sin llamar a la herramienta.
```

Razón: Esta es la regla más importante para la **eficiencia**. OpenCode tiende a describir lo que va a hacer en vez de hacerlo directamente. Esto obliga a **actuar** en vez de **narrar**.

Ejemplo de lo que NO debe hacer:
> "Voy a leer el archivo de configuración para ver qué modelos tienes..."

Ejemplo de lo que SÍ debe hacer:
> *(llama directamente a la herramienta Read)*

### 🛠️ Elevación de privilegios 

```
- No existen sudo ni pkexec en Windows
- Eleva con UAC: Start-Process ... -Verb RunAs (agente) o "Ejecutar como administrador" (Antonio)
- El instalador se auto-eleva si no tiene privilegios
```

> ⚠️ **Nota Windows:** no existen `sudo` ni `pkexec`. En Windows la elevación se hace mediante **UAC** ("Ejecutar como administrador"). Cuando el agente necesite privilegios, debe lanzar el proceso con `Start-Process -Verb RunAs` (aparecerá la ventana de UAC para que Antonio acepte).

```powershell
Start-Process powershell -Verb RunAs -ArgumentList "-ExecutionPolicy Bypass -File C:\ruta\script.ps1"
```

Razón: en Linux `sudo` pedía la contraseña por terminal (imposible en la TUI) y `pkexec` abría una ventana gráfica. En Windows el equivalente es UAC.

---

## Sección 2: PROCEDIMIENTOS TÉCNICOS

### Sincronización con la copia de seguridad  — OBLIGATORIO

Explica el **sistema de dos directorios**:

```
C:\Users\anmarui74\.config\opencode\   ↑ Activo (el que usa OpenCode)
D:\Linux\Config\opencode-win\      ↑ Copia de seguridad (para reinstalar desde limpio)
```

#### Flujo de trabajo al modificar algo:

```
1. Modificas en C:\Users\anmarui74\.config\opencode\
2. COPIA el archivo a D:\Linux\Config\opencode-win\ (misma estructura)
3. Actualiza los scripts de instalación/sincronización si es necesario
4. Ejecuta el backup/sincronización correspondiente
```

> ⚠️ **No aplica en Windows:** el flujo original usaba `backup-opencode.sh`, `bootstrap-ocv.sh` y `restore.sh` (Bash + tarball `.tar.gz`). En Windows no hay tarballs: el instalador es `D:\Linux\Config\opencode-win\instalar-opencode-win.ps1` y la sincronización se hace copiando ficheros (`Copy-Item`). El flujo completo lo orquesta `scripts\backup-completo.ps1` (setup + manuales + sync + grafo + `auth.json` + dotfiles + `F:` + espejo del vault + auditoría final), que delega el copiado en `scripts\backup-opencode.ps1`; el comando `sync-opencode.ps1` es el sync de config y el espejo de Obsidian.

### Atención al instalador  — IMPORTANTE

El instalador `D:\Linux\Config\opencode-win\instalar-opencode-win.ps1` es el **instalador completo** del setup en Windows.

#### Reglas:

- Cada cambio en `C:\Users\anmarui74\.config\opencode\` debe reflejarse en el instalador
- Antes de un backup, hay que **revisar** que el instalador incluya TODOS los archivos actuales
- El instalador coloca la configuración en `C:\Users\anmarui74\.config\opencode\`

> ⚠️ **No aplica en Windows:** el `setup-opencode-completo.sh` con heredocs embebidos es específico de Linux. En Windows se usa el instalador `.ps1`.

---

## Sección 3: PERSISTENCIA DE DATOS Y RECUPERACIÓN

### Variables de entorno 

El `.env` contiene credenciales y rutas sensibles. En Windows se puede cargar en la sesión actual con `$env:VAR` o definirse como variables de entorno de usuario.

```powershell
# Cargar el .env en la sesión actual (equivalente a "set -a; source .env; set +a")
Get-Content "C:\Users\anmarui74\.config\opencode\.env" | ForEach-Object {
  if ($_ -match '^\s*([^#][^=]+)=(.*)$') {
    Set-Item -Path "Env:$($matches[1].Trim())" -Value $matches[2].Trim()
  }
}

# Consultar una variable
$env:MEMORY_FILE_PATH
```

> ⚠️ **Nota Windows:** no existe `set -a; source .env; set +a`. Usa variables de entorno de usuario (panel de sistema o `[Environment]::SetEnvironmentVariable`) o cárgalas en la sesión como se muestra arriba.

### Inicialización tras reinicio 

```powershell
ocv-status
```

Verifica:
1. **LM Studio** activo en puerto 1234
2. **Modelos** disponibles
3. **Grafo de memoria** persistente
4. **PWAs** (si aplica)
5. **Variables de entorno** (.env)

> ⚠️ **No aplica en Windows:** el script `init-opencode.sh` es de Linux. En Windows el arranque/chequeo se hace con las funciones del perfil de PowerShell (`ocv` arranca LM Studio + proxy + OpenCode; `ocv-status` muestra el estado).

### Backup del grafo de memoria 

```
Directorio: D:\Linux\Config\opencode-win\data\memory\
Formato:    mcp-memory-backup-{fecha}.jsonl
Retención:  30 días
```

El grafo de memoria es un archivo **JSONL** (una línea JSON por entidad) que contiene todas las entidades, observaciones y relaciones que el asistente ha aprendido.

El grafo se respalda copiando el archivo activo a la carpeta de backups:
1. **Copia con fecha** en `D:\Linux\Config\opencode-win\data\memory\mcp-memory-backup-{fecha}.jsonl`
2. **Retención** de 30 días

El grafo activo vive en `C:\Users\anmarui74\.config\opencode\data\memory\memory.jsonl`.

> ⚠️ **Nota Windows:** no hay `systemd` ni tarballs automáticos. La copia periódica se programa con el **Programador de tareas** de Windows, que ejecuta un script PowerShell de backup.

### Recuperación del grafo 

Si el grafo se pierde o corrompe:

```powershell
# 1. Localizar el backup más reciente
Get-ChildItem "D:\Linux\Config\opencode-win\data\memory\mcp-memory-backup-*.jsonl" |
  Sort-Object LastWriteTime -Descending | Select-Object -First 1

# 2. Copiar el backup a la ruta activa del grafo (MEMORY_FILE_PATH)
Copy-Item "D:\Linux\Config\opencode-win\data\memory\mcp-memory-backup-XXXX.jsonl" `
  "C:\Users\anmarui74\.config\opencode\data\memory\memory.jsonl" -Force
```

Alternativa: reinstalar/restaurar con `D:\Linux\Config\opencode-win\instalar-opencode-win.ps1`, que coloca `data\memory\memory.jsonl` en la ruta activa.

### Recordatorio MCP memory  — IMPORTANTE

Al usar `memory_add_observations` o `memory_delete_observations`, **CADA observación** del array DEBE incluir el campo `entityName` junto a `contents`. Si falta `entityName`, el MCP devuelve error `-32602` (Input validation error). Formato correcto:

```json
{"observations": [
  {"entityName": "Nombre de la entidad", "contents": ["observación 1", "observación 2"]}
]}
```

> 📍 Este recordatorio se añadió el **10/08/2026** porque el asistente repetía el error de omitir `entityName` al usar las herramientas de memoria. Mismo formato para `memory_create_relations` (cada relación necesita `from`, `to`, `relationType`).

### Timeline completo

La TUI de OpenCode (Ctrl+X G) solo muestra las últimas ~6 peticiones (límite hardcodeado; el PR #26861 que lo arregla sigue abierto, sin mergear).

En Windows el historial completo lo da `scripts\timeline-completo.ps1` (función `timeline-completo` del perfil), que lee `C:\Users\anmarui74\.local\share\opencode\opencode.db` con el módulo `sqlite3` de Python:

```powershell
timeline-completo                 # historial de la sesión actual
timeline-completo <id_sesion>     # historial de una sesión concreta
timeline-completo -Sesiones       # lista las sesiones recientes
timeline-completo -Buscar "texto" # busca en todas las sesiones
```

### Vigilancia del fix del timeline

El PR #26861 de OpenCode corrige el límite del timeline. Si se mergea, avisa para retirar `timeline-completo`.

> ⚠️ En Windows el script `scripts\check-timeline-fix.ps1` **aún no existe** (pendiente de portar). La ejecución automática cada 3 días se haría con una **tarea programada** de Windows.

### Directorios de datos 

| Directorio | Contenido |
|------------|-----------|
| `C:\Users\anmarui74\.config\opencode\data\` | Logs, estado |
| `C:\Users\anmarui74\.config\opencode\data\memory\` | Grafo de memoria persistente |
| `D:\Linux\Config\opencode-win\data\memory\` | Copias de seguridad del grafo |
| `C:\Users\anmarui74\.config\opencode\.env` | Variables de entorno seguras |

---

## Sección 4: AVANZADO

Esta sección está pensada principalmente para cuando se usa **DeepSeek** u otros modelos que puedan necesitar instrucciones más detalladas para tareas específicas.

### PWAs - Abrir 

> ⚠️ **No aplica en Windows:** las PWAs del setup de Linux se lanzaban desde archivos `.desktop` (`chrome-<app-id>-Profile_2.desktop`) en el Escritorio. En Windows Chrome instala las PWAs como accesos directos `.lnk`, no `.desktop`.

### PWAs - Cerrar 

> ⚠️ **No aplica en Windows:** el cierre por puerto de depuración se mantiene conceptualmente, pero el comando `pkill` es de Linux. En Windows se cierran con `Stop-Process`:

```powershell
# Cerrar una PWA específica vía DevTools Protocol
Invoke-RestMethod -Uri "http://localhost:9222/json/close/<ID>"

# Cerrar todo Chrome con depuración remota
Get-Process chrome | Where-Object { $_.CommandLine -like "*remote-debugging-port*" } | Stop-Process
```

### Chrome debug 

```powershell
Start-Process "C:\Program Files\Google\Chrome\Application\chrome.exe" `
  -ArgumentList "--user-data-dir=$env:TEMP\chrome-debug-profile",
                "--profile-directory=DebugProfile",
                "--remote-debugging-port=9222",
                "--remote-allow-origins=*",
                "about:blank"
```

Lanza Chrome en modo depuración con un perfil temporal, necesario para controlar PWAs remotamente.

> ⚠️ **Nota Windows:** no hay `nohup` ni `/tmp`; se usa `Start-Process` y la variable `$env:TEMP`.

### Carga automática al abrir opencode/ocv 

Al ejecutar `ocv`, el lanzador carga automáticamente:

1. **Servidor LM Studio** (puerto 1234)
2. **Modelo Qwen3.8-9B Q6_K** con 80 000 de contexto
3. **Proxy** en puerto 4001 con métricas de tokens/s

La carga ocurre solo al abrir `ocv`/`opencode` (no hay servicio que cargue el modelo al iniciar sesión).

> 📍 **Perfil cloud:** `ocv-cloud` NO carga el modelo local en VRAM.

> ⚠️ **No aplica en Windows:** el lanzador `start-opencode-server.sh` es de Linux. En Windows el arranque lo hace la función **`ocv`** del perfil de PowerShell (`C:\Users\anmarui74\OneDrive\Documentos\WindowsPowerShell\Microsoft.PowerShell_profile.ps1`).

### Perfiles por lanzador 

Cada comando del perfil de PowerShell cumple una función distinta:

| Comando | Archivo de config | MCPs | LM Studio (VRAM) |
|---------|-------------------|------|------------------|
| `ocv` | `opencode.jsonc` (global/base) | Todos (5) | ✅ Carga modelo |
| `ocv-local` | `opencode-local.json` | `fetch`, `filesystem`, `memory` | ✅ Carga modelo |
| `ocv-cloud` | `opencode-cloud.json` | Todos (5) | ❌ NO carga modelo |
| `ocv-status` | — | — | Muestra el estado del sistema (LM Studio, proxy y TTS) |
| `tts-server` | — | — | Gestiona el servidor TTS persistente |

En cloud: agente local desactivado (`agents.local.disabled`) y providers `lmstudio`/`local` bloqueados (`experimental.policies`).

> ⚠️ **Nota Windows:** las funciones disponibles son `ocv` (global), `ocv-local` (local con MCPs esenciales), `ocv-cloud` (cloud estricto), `ocv-status` y `tts-server`.

### Iniciar LM Studio manualmente 

```powershell
# Recomendado: la función ocv arranca LM Studio + proxy + OpenCode local
ocv

# Control manual del servidor LM Studio
& "C:\Users\anmarui74\.lmstudio\bin\lms.exe" server start
```

> ⚠️ **No aplica en Windows:** los scripts `start-lmstudio.sh` y `start-lmstudio-server.sh` son de Linux.

### Liberar VRAM 

Si el modelo se satura, usar:

```powershell
& "C:\Users\anmarui74\.lmstudio\bin\lms.exe" unload --all
```

### Tokens/s (todas las fuentes, sección 4)

#### En la TUI — barra lateral MiMo

Plugin TUI propio (`plugins\antonio.sidebar-mimo\tui.tsx`, auto-descubierto por V2). En la barra lateral muestra el bloque **Context** (tokens usados, % del límite, límite del modelo, **t/s** y coste), el directorio de trabajo y los ficheros de instrucciones. Funciona para TODOS los providers (local, NVIDIA y cloud) porque engancha los eventos de mensaje de OpenCode.

> ⚠️ El antiguo plugin npm `opencode-throughput` ya **no está instalado**; su función la cubren la barra MiMo y el proxy (puerto 4001).

#### Proxy local (puerto 4001)

El proxy `lmstudio-proxy.py` (versión con métricas, 05/09/2026) reenvía a LM Studio y además:
- Registra métricas por request en `data\metrics.json` (`METRICS_EXPORT_PATH`).
- Inyecta `stats.tokens_per_second` en respuestas no-streaming.

#### Dashboard web (puerto 4200)

> ⚠️ **No implementado en Windows.** En Linux, `lmstudio-metrics-server.py` servía en `http://localhost:4200` el histórico de velocidad, tokens y peticiones del proxy. En Windows las métricas quedan en `data\metrics.json` y en la barra lateral MiMo.

Método rápido por terminal:

```powershell
$r = Invoke-RestMethod -Uri "http://localhost:4001/v1/chat/completions" -Method Post `
  -ContentType "application/json" `
  -Body '{"model":"qwen3.8-9b","messages":[{"role":"user","content":"hola"}]}'
"Prompt: $($r.usage.prompt_tokens) tok"
"Generados: $($r.usage.completion_tokens) tok"
"Velocidad: $($r.stats.tokens_per_second) tok/s"
```

> ⚠️ **Nota Windows:** `python3` no existe; el intérprete es `C:\Python314\python.exe` (invocable como `python`).

---

## Sección 5: CHECKLIST

### Checklist

```
CHECKLIST ANTES DE RESPONDER:
- ¿Respuesta en español?
- ¿Fecha/hora en formato España?
- ¿Decimales con coma?
- Si pregunta por el tiempo: ¿he usado AEMET (o wttr.in de respaldo)?
- ¿He usado la herramienta directamente en vez de describir lo que haría?
```

Es una **auto-verificación** que el asistente debe repasar mentalmente antes de enviar cada respuesta. Cubre los 5 puntos más críticos que tienden a fallar:

| Pregunta | Por qué es importante |
|----------|----------------------|
| ¿Español? | OpenCode a veces cambia solo al inglés |
| ¿Formato España? | Fechas y horas incorrectas si no se forza el formato |
| ¿Decimales con coma? | Por defecto los modelos usan punto |
| ¿Tiempo con AEMET? | Es la API oficial; wttr.in queda como respaldo |
| ¿Herramienta directa? | La regla de ORO: actuar, no narrar |

---

## Cómo interpretar las reglas

### Prioridad

1. **OBLIGATORIO / APLICAR SIEMPRE** → Reglas inquebrantables
2. **IMPORTANTE** → Deben cumplirse siempre que apliquen
3. **Sin marcador** → Directrices generales

### Modificaciones futuras

Si quieres modificar AGENTS.md en Windows:

1. Edita `C:\Users\anmarui74\.config\opencode\AGENTS.md` (el activo: es el único que se toca a mano).
2. **Sincroniza** con `scripts\sync-opencode.ps1` (o con el backup completo, que lo llama). Deja el fichero en los **dos** destinos del esquema: `config\AGENTS.md` (el desplegable, el que usa el instalador) y `AGENTS.md` en la raíz (espejo plano, lo exige `check-setup-completo.ps1`). **Ya no hay que copiar a mano.**
3. **Actualiza**, si el cambio afecta a la instalación, `D:\Linux\Config\opencode-win\instalar-opencode-win.ps1` (despliega desde `config\`).
4. **Regenera** la copia de seguridad con `scripts\backup-completo.ps1`: ejecuta el flujo completo (verifica el setup, comprueba que estos manuales reflejen la configuración real con `check-documentacion.ps1`, sincroniza, refresca el vault de Obsidian, verifica hash a hash, rehace los dotfiles sin claves y publica en `F:`). El copiado lo hace `scripts\backup-opencode.ps1`.

> ⚠️ **No aplica en Windows:** el paso original "regenerar backup con `bash ~/Config/opencode/backup-opencode.sh`" es de Linux.

### Notas sobre el "locucionero"

El término aparece en la línea 114:
> "Mi locucionero filtra estos iconos automáticamente antes del TTS, sin necesidad de configuración extra"

Es una **nota para Antonio** (no para el asistente). Le indica que puede usar emojis con libertad porque el sistema de voz los filtra automáticamente.

> ✅ **Sí aplica en Windows:** el filtro está implementado en `voice\speak.ps1` y `voice\kokoro-tts.py`, que quitan emojis, ANSI y dibujos de caja antes de pasar el texto al TTS. Por eso se pueden usar emojis sin que la voz los lea.

---

> 📁 Activo: `C:\Users\anmarui74\.config\opencode\AGENTS.md` · Copia desplegable: `D:\Linux\Config\opencode-win\config\AGENTS.md` · Copia (espejo plano): `D:\Linux\Config\opencode-win\AGENTS.md` · Manual: `D:\Linux\Config\opencode-win\documentacion\06-agents-md.md`

