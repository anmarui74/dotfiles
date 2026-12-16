# 📜 AGENTS.md — Reglas de comportamiento de OpenCode

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| 📜 Reglas del sistema | 26/07/2026 · rev. 16/12/2026 | Antonio |

> Instrucciones del sistema que OpenCode carga al inicio de cada sesión
>
> 📌 Este manual cita las secciones de `AGENTS.md` **por su título**, no por número de línea:
> el archivo cambia a menudo y los números quedaban desfasados.

---

## 📑 Índice


1. [¿Qué es AGENTS.md?](#qué-es-agentsmd)
2. [Estructura general del archivo](#estructura-general)
3. [Sección 1: REGLAS OBLIGATORIAS](#sección-1-reglas-obligatorias)
4. [Sección 2: PROCEDIMIENTOS TÉCNICOS](#sección-2-procedimientos-técnicos)
5. [Sección 3: PERSISTENCIA DE DATOS Y RECUPERACIÓN](#sección-3-persistencia-de-datos-y-recuperación)
6. [Sección 4: AVANZADO](#sección-4-avanzado)
7. [Sección 5: CHECKLIST](#sección-5-checklist)
8. [Cómo interpretar las reglas](#cómo-interpretar-las-reglas)

---

## ¿Qué es AGENTS.md?

`AGENTS.md` es el archivo que se pasa como **instrucciones del sistema** a OpenCode. Se carga al inicio de cada sesión y actúa como la **constitución** que el asistente debe seguir.

### ¿Cómo se carga?

OpenCode **descubre `AGENTS.md` automáticamente** en la raíz de su configuración
(`~/.config/opencode/AGENTS.md`). Además, desde el **17/11/2026** la clave `instructions`
**sí está activa** en `opencode.json` y apunta a la ruta **absoluta**
`/home/antonio/.config/opencode/instructions/contexto-extra.md` (alimenta el bloque
«Instrucciones» de la barra lateral). Historia: se retiró el 19/09/2026 creyendo que era inerte,
pero la comprobación del 17/11/2026 contra el esquema y el binario demostró que **sí carga sus
entradas**. ⚠️ Las rutas **relativas** se resuelven contra el proyecto (no contra la config) y se
ignoran en silencio, y **no** hay que añadir `AGENTS.md` ahí: se autodescubre (global y `$HOME`) y
se duplicaría en cada petición.

### ¿Por qué es importante?

Define **TODO** el comportamiento del asistente:
- Cómo debe comunicarse (idioma, formato, emojis)
- Qué procedimientos seguir (sincronización, backups)
- Cómo responder a preguntas específicas (tiempo, hardware)
- Qué NO debe hacer (sudo, comandos de detección)

---

## Estructura general

El archivo se organiza en **5 bloques** (el contenido ha crecido con la migración a V2):

```
1. REGLAS OBLIGATORIAS (APLICAR SIEMPRE)
   ├── Git: NUNCA commit ni push (los hace siempre Antonio a mano)
   ├── Usuario · Idioma · Formato
   ├── Formato de manuales y README (plantilla obligatoria)
   ├── Consultar el tiempo (AEMET OpenData; respaldo wttr.in)
   ├── Consultar hardware (leer data/hardware/index.json)
   ├── Uso de herramientas (actuar, no narrar)
   ├── Shell del sistema (ZSH usuario vs Bash agentes)
   ├── Pronunciación de Antonio (entrada por voz)
   ├── Elevación de privilegios (agente → pkexec; terminal → sudo)
   ├── Consultar documentación oficial ante problemas
   └── Verificar hechos antes de afirmar

2. PROCEDIMIENTOS TÉCNICOS
   ├── OpenCode V2 (2.5.x): cambios importantes (config, plugins TUI, voz, sintaxis, LSP…)
   ├── Sincronización con Config/opencode (estructura + fidelidad de manuales)
   └── Atención a setup-opencode-completo.sh

3. PERSISTENCIA DE DATOS Y RECUPERACIÓN
   ├── Variables de entorno · Inicialización
   ├── Backup y recuperación del grafo de memoria
   ├── Recordatorio MCP memory (entityName)
   ├── Timeline completo (timeline-completo) · vigilancia PR #26861 RETIRADA
   ├── Vigilancia del issue #39164 — RETIRADA (12/10/2026)
   ├── Tecla `l` tragada en la TUI V2 (resuelto)
   └── Directorios de datos

4. AVANZADO (uso con DeepSeek)
   ├── PWAs (abrir/cerrar) · Chrome debug
   ├── Arranque de motores bajo petición (ocv/ocv-local) · Perfiles por lanzador
   ├── Proveedor NVIDIA: ranking y metodología de selección
   ├── Iniciar LM Studio manualmente · Liberar VRAM
   └── Tokens/s (TUI, proxy 4001, dashboard 4200)

5. CHECKLIST ANTES DE RESPONDER
```

> 📌 Las referencias a números de línea de las secciones siguientes son **orientativas**:
> el archivo ha crecido con las actualizaciones y la numeración cambia con frecuencia.

### Estructura de `~/Config/opencode/` (desde 09/08/2026)

```
Config/opencode/
├── backups/opencode/          # Tarballs de backup de OpenCode (1/día, retención 30 días)
├── backups/                   # Backups del grafo de memoria (mcp-memory-backup-*.jsonl; 1/día, retención 30 días)
├── data/onlyoffice-ai/        # Integración IA de OnlyOffice
├── documentacion/             # Manuales de configuración en Markdown (respaldo)
├── sesion-opencode/           # Setup completo desde limpio + scripts sincronizados
└── raíz: AGENTS.md, backup-opencode.sh, bootstrap-ocv.sh, sync-opencode.sh, sync-obsidian.sh
    + enlace simbólico setup-opencode-completo.sh → sesion-opencode/ (sin duplicar)
```

El AGENTS.md documenta esta estructura y exige mantener la raíz limpia. Además, desde el 10/10/2026 los manuales se **espejan en el vault de Obsidian** con `sync-obsidian.sh` (automático al guardar y en cada sync de 30 min; ver `05-configuracion-adicional.md`).

---

## Sección 1: REGLAS OBLIGATORIAS

### 🚫 Git: nunca commit ni push — OBLIGATORIO

```
## 🚫 Git: NUNCA hacer commit ni push (SOLO Antonio)
- El agente NO ejecuta git commit ni git push, ni en ~/Documentos/dotfiles
  ni en ningún repo de GitHub. Los commits y pushes los hace siempre Antonio a mano.
- El agente SÍ puede editar archivos, dejar la copia de dotfiles generada por
  backup-opencode.sh/sync-opencode.sh y verificar que no hay claves.
```

Razón: el repositorio de dotfiles es de Antonio y publica secretos potenciales; el agente prepara y
verifica, pero la publicación la decide él. Al terminar un cambio, deja los archivos listos y le avisa.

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

Es un concepto importante. Cuando el TTS lee el texto en voz alta, los emojis como ✈️ serían leídos como "avión" o "icono de avión". El **locucionero** es un filtro (implementado en el script de locución activo `speak-kokoro-gpu`, y también en `speak` para el motor de reserva) que elimina los emojis ANTES de pasar el texto al TTS (Kokoro v1.0 en GPU), permitiendo que el asistente use emojis en pantalla sin que el TTS los lea.

#### Formato de fecha y hora

| Concepto | Estilo España | Ejemplo |
|----------|--------------|---------|
| Fecha | dd/mm/aaaa | 26/07/2026 |
| Hora | 24h | 14:30 |
| Decimales | coma | 3,14 |
| Moneda | símbolo € | 25 € |
| Temperatura | °C | 32 °C |
| Velocidad | km/h | 120 km/h |
| Distancia | km / m | 5 km |

### ☁️ Consultar el tiempo — IMPORTANTE

```
Para preguntas sobre el tiempo, usar la API oficial de AEMET OpenData (curl):
1. GET https://opendata.aemet.es/opendata/api/prediccion/especifica/municipio/horaria/04074?api_key=$AEMET_API_KEY
2. Descargar la URL que devuelve el campo "datos" (válida ~5 min)
ID de Pechina: 04074 · api_key en $AEMET_API_KEY (.env)

⚠️ Respaldo si AEMET falla: https://wttr.in/{ciudad}?format=j1&m&lang=es
```

Razón: AEMET es la fuente oficial española. El `api_key` se carga del `.env`
(`set -a; source ~/.config/opencode/.env; set +a`). La respuesta de AEMET viene en
ISO-8859-15 (hay que convertir con `iconv -f ISO-8859-15 -t UTF-8`). Si AEMET no responde,
se usa wttr.in como respaldo.

### 💻 Consultar hardware — IMPORTANTE

```
Cuando Antonio pregunte sobre su hardware, LEE el archivo:
~/.config/opencode/data/hardware/index.json

Para consultas puntuales NO hace falta ejecutar comandos de detección
(inxi, lspci, dmidecode…): usa el JSON.
```

Razón: ejecutar `inxi`/`lspci` en cada consulta es lento y consume recursos; el `index.json` ya contiene **toda** la información del sistema (generada una sola vez). Contiene **13 secciones** (más `meta`) con datos de OS, CPU, RAM, placa base, GPU NVIDIA/AMD, monitores, almacenamiento, red, sensores, USB, audio y kernel/boot.

> ⚠️ Esa prohibición **NO contradice** el uso de `inxi`: es precisamente lo que **genera** el
> JSON. El **escaneo** (`hardware-query.py scan`) y el **informe del sistema**
> (`documentacion/09-informe-sistema.md`) **sí** usan `inxi`, `lspci`, `dmidecode`, `smartctl`,
> `nvidia-smi` y `sensors`. La regla solo aplica a las **consultas sueltas**.

Consulta rápida desde terminal:
```bash
source ~/.config/opencode/hardware-query.sh && hw_query <campo>
```

### 🔧 Uso de herramientas — OBLIGATORIO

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
- El AGENTE NUNCA usa `sudo` para comandos que requieran contraseña: usa SIEMPRE `pkexec`
- Ejemplo: `pkexec apt update` en vez de `sudo apt update`
- Diferencia clave: `pkexec` es para el agente (no tiene terminal interactiva);
  los scripts que Antonio ejecuta en SU terminal SÍ pueden usar `sudo`
```

Razón: `sudo` pide la contraseña por terminal, pero el agente se ejecuta en un entorno sin terminal interactiva. `pkexec` abre una **ventana gráfica** donde Antonio puede escribir la contraseña cómodamente.

---

## Sección 2: PROCEDIMIENTOS TÉCNICOS

### OpenCode V2 (2.5.x) — resumen operativo

> 🕓 **24/10/2026:** la cronología completa de la migración V1→V2 (fechas, PRs, issues y
> decisiones) se movió a `12-historial-migracion-v2.md` para no inyectarla en cada petición.
> En `AGENTS.md` queda solo el resumen que cambia el día a día.

AGENTS.md documenta lo esencial de **V2 (2.5.1, 13/12/2026)**:

- Config TUI: `tui.json` → **`cli.json`**; los plugins TUI V1 no funcionan (los nuevos van en `plugins/<nombre>/tui.tsx`).
- Ciclo de agentes primarios: **`Shift+Tab`** (ya no `Tab`); fallback `Ctrl+X → A`.
- Sintaxis canónica V2 (`providers`, `agents`, `permissions`, `mcp.servers`, `system`, `disabled`); `small_model` → `agents.title.model` y `disabled_providers` → `policies` (`experimental.policies` quedó deprecada en V2).
- NVIDIA: `providers.nvidia.whitelist` la aplica el plugin `nvidia-filter` (V2 ignora esa clave).
- LSP: V2 **no ejecuta** servidores LSP (bloque retirado; usar `basedpyright`, `tsc --noEmit`, `shellcheck`… por terminal).
- `instructions` **sí carga** (clave del esquema raíz): hoy apunta a `instructions/contexto-extra.md` con ruta absoluta; `AGENTS.md` se **autodescubre** y no debe repetirse ahí.

### Sincronización con Config/opencode — OBLIGATORIO

Explica el **sistema de dos directorios**:

```
~/.config/opencode/     ← Activo (el que usa OpenCode)
~/Config/opencode/      ← Backup (para reinstalar desde limpio)
```

#### Flujo de trabajo al modificar algo:

```
1. Modificas en ~/.config/opencode/
2. COPIA el archivo a ~/Config/opencode/ (misma estructura)
3. Actualiza scripts de instalación si es necesario:
   - backup-opencode.sh  → empaqueta el backup
   - bootstrap-ocv.sh    → instalación desde limpio
   - restore.sh          → va dentro del tarball
4. Pone al día ~/Documentos/api-keys-opencode.md con TODAS las claves vigentes
5. Ejecuta el comando único: `bash ~/.config/opencode/backup-completo.sh`
   (setup → manuales → sync + espejo → hash activo/respaldo → tarball y dotfiles)
6. Verifica el tarball y que no quedan copias del setup sueltas
7. 🚫 NO hace git commit ni git push: eso lo hace siempre Antonio a mano
```

🔐 **Secretos (NUNCA en `~/Documentos/dotfiles/`)**: `.env` y `*.env`, `auth.json`, el directorio
`credenciales/`, los tarballs `*.tar.gz` y **`service.json`** — la password del servicio local V2
(su copia viva es `~/.local/state/opencode/service.json`). ⚠️ El `git grep` de claves **no la
detecta** (busca formas de API key, no contraseñas sueltas): la comprobación aparte es
`find ~/Documentos/dotfiles -name 'service.json*'`, que debe salir **vacío**.

#### 📝 Fidelidad de los manuales y espejo en Obsidian

- **Espejo en Obsidian (automático):** `sync-opencode.sh` ejecuta `sync-obsidian.sh` en cada ciclo (30 min) y la unidad `sync-obsidian.path` al guardar un manual → cualquier cambio en `documentacion/*.md` llega solo al vault.
- **Revisión de fidelidad (automática desde el 07/11/2026):** `check-documentacion.py` deriva de los JSON reales el modelo raíz, los modelos de cada agente, el tamaño del whitelist NVIDIA, el nº de MCP y la versión del CLI, y avisa si un manual no los refleja; también valida la plantilla (H1 + tabla de estado + índice) en los manuales numerados y en el README. Avisa por defecto; con `--estricto` aborta.
- **El backup solo verifica los heredocs embebidos** (`AGENTS.md`, `documentacion/hardware-info.md`, `documentacion/README-hardware.md`) y la cobertura del instalador; el resto de manuales los cubre `check-documentacion.py` y la revisión manual.
- 🔔 **Desde el 24/10/2026** `check-setup-completo.sh` añade un **aviso** (no bloqueante) con los
  manuales cuya cabecera `rev.` lleva más de **120 días** sin actualizarse.

### Atención a setup-opencode-completo.sh — IMPORTANTE

Este script es el **instalador completo embebido**. Contiene toda la configuración dentro de sí mismo (es un script autocontenido).

#### Reglas:

- Cada cambio en `~/.config/opencode/` debe reflejarse en `setup-opencode-completo.sh`
- Antes de un backup, hay que **revisar** que el script incluya TODOS los archivos actuales
- **Única copia en disco**: `~/Config/opencode/sesion-opencode/setup-opencode-completo.sh` (ni en la raíz de `~/.config/opencode/` ni en `sesion-opencode/scripts/`)

---

## Sección 3: PERSISTENCIA DE DATOS Y RECUPERACIÓN

### Variables de entorno

```bash
set -a; source /home/antonio/.config/opencode/.env; set +a
```

- Usa `set -a` para exportar automáticamente todas las variables
- El `.env` contiene credenciales y rutas sensibles

### Inicialización tras reinicio

```bash
bash /home/antonio/.config/opencode/init-opencode.sh
```

Verifica:
1. **LM Studio** activo en puerto 1234
2. **Modelos** disponibles
3. **Grafo de memoria** persistente
4. **PWAs** en el Escritorio
5. **Variables de entorno** (.env)

### Backup del grafo de memoria

```
Directorio: /home/antonio/Config/opencode/backups/
Formato:    mcp-memory-backup-{fecha}.jsonl
Retención:  30 días (solo la última copia de cada día: poda diaria)
```

El grafo de memoria es un archivo **JSONL** (una línea JSON por entidad) que contiene todas las entidades, observaciones y relaciones que el asistente ha aprendido.

### Recuperación del grafo

Si el grafo se pierde o corrompe:

```bash
# 1. Localizar backup más reciente
ls -t /home/antonio/Config/opencode/backups/mcp-memory-backup-*.jsonl | head -1

# 2. Copiar el backup a la ruta activa del grafo (MEMORY_FILE_PATH)
cp /home/antonio/Config/opencode/backups/mcp-memory-backup-*.jsonl \
   /home/antonio/.config/opencode/data/memory/memory.jsonl
```

### Recordatorio MCP memory — IMPORTANTE

Al usar `memory_add_observations` o `memory_delete_observations`, **CADA observación**
del array DEBE incluir el campo `entityName` junto a `contents`. Si falta `entityName`,
el MCP devuelve error `-32602` (Input validation error). Formato correcto:

```json
{"observations": [
  {"entityName": "Nombre de la entidad", "contents": ["observación 1", "observación 2"]}
]}
```

> 📌 Este recordatorio se añadió el **10/08/2026** porque el asistente repetía el error
> de omitir `entityName` al usar las herramientas de memoria. Mismo formato para
> `memory_create_relations` (cada relación necesita `from`, `to`, `relationType`).

### Timeline completo

La TUI de OpenCode (Ctrl+X G) solo muestra las últimas ~6 peticiones (límite hardcodeado;
el PR #26861 se cerró sin mergear el 10/10/2026, así que `timeline-completo` sigue siendo
necesario). Para ver el historial completo:

```bash
~/.local/bin/timeline-completo                # Sesión actual
~/.local/bin/timeline-completo <id_sesión>    # Sesión concreta
~/.local/bin/timeline-completo --sesiones     # Listar sesiones
~/.local/bin/timeline-completo --buscar "txt" # Buscar en todas
```

Lee directamente de `~/.local/share/opencode/opencode.db` (sqlite3). Todas las peticiones
de Antonio están guardadas ahí aunque la TUI no las muestre.

### Vigilancia del fix del timeline — RETIRADA (12/10/2026)

El vigilante `check-timeline-fix.sh` + su timer se **retiraron el 12/10/2026**: el PR #26861 quedó cerrado sin mergear el **10/10/2026**. `timeline-completo` sigue siendo necesario.

### Directorios de datos

| Directorio | Contenido |
|------------|-----------|
| `~/.config/opencode/data/` | Logs, estado |
| `~/.config/opencode/data/memory/` | Grafo de memoria persistente |
| `~/Config/opencode/backups/` | Copias de seguridad del grafo |
| `~/.config/opencode/.env` | Variables de entorno seguras |

---

## Sección 4: AVANZADO

Esta sección está pensada principalmente para cuando se usa **DeepSeek** u otros modelos que puedan necesitar instrucciones más detalladas para tareas específicas.

### PWAs - Abrir

```
1. Leer /home/antonio/Escritorio
2. Buscar archivo chrome-<app-id>-Profile_2.desktop
3. Ejecutar línea Exec= del archivo
```

Las PWAs (Progressive Web Apps) se instalan como accesos directos en el Escritorio con nombres como `chrome-<app-id>-Profile_2.desktop`. La línea `Exec=` contiene el comando completo para lanzarlas.

### PWAs - Cerrar

```bash
# Cerrar una PWA específica
curl -s http://localhost:9222/json/close/<ID>

# Cerrar todo Chrome
pkill -f "chrome.*remote-debugging-port"
```

Usa el puerto de depuración remota (9222) para comunicarse con Chrome.

### Chrome debug

```bash
nohup /opt/google/chrome/google-chrome \
  --user-data-dir="/tmp/chrome-debug-profile" \
  "--profile-directory=DebugProfile" \
  --remote-debugging-port=9222 \
  "--remote-allow-origins=*" \
  about:blank > /dev/null 2>&1 &
```

Lanza Chrome en modo depuración con un perfil temporal, necesario para controlar PWAs remotamente.

### Carga de motores al abrir opencode/ocv

**Política del 16/11/2026: ningún motor local se arranca solo.** El lanzador `start-opencode-server.sh` abre la TUI **sin cargar ningún modelo** (0 GB de VRAM y 0 GB de RAM extra). Los motores se levantan solo si se piden explícitamente:

| Comando | Strata (`:8090`) | LM Studio | Modelo 9B |
|--------|------------------|-----------|-----------|
| `ocv`, `opencode` | ❌ **no se arranca** | no se toca | ❌ no se carga |
| `STRATA=1 ocv` | ✅ bajo petición | no se toca | ❌ |
| `LMSTUDIO=1 ocv` | ❌ no se arranca | servidor + proxy | ✅ se carga |
| `ocv-local`, `opencode-local` | ✅ **Strata** (perfil local) | no se toca | ❌ |
| `ocv-cloud`, `opencode-cloud` | ❌ (perfil nube) | no se toca | ❌ |

⚠️ Nunca se cargan los dos motores a la vez: con Strata en pie solo quedan ~400 MiB libres de
VRAM (usa ~15,6 de 16 GB). Con `STRATA=1`, el lanzador ejecuta
`systemctl --user start strata` y espera hasta 90 s al puerto 8090; sin esa variable **no se
toca Strata**. Variables de escape: `STRATA=1` (pedirlo), `SKIP_STRATA=1` (saltarlo) y
`LMSTUDIO=1` (pedir el 9B).

El servicio systemd `init-opencode.service` está **DESHABILITADO** (no carga el modelo al iniciar sesión).

> 📌 **Perfil cloud:** `ocv-cloud`/`opencode-cloud` exporta `SKIP_LMSTUDIO=1`, por lo que
> `start-opencode-server.sh` NO toca LM Studio **ni arranca Strata**.

### Perfiles por lanzador

Cada comando usa **SU archivo de config** vía `OPENCODE_CONFIG`. Nada se copia nunca sobre `opencode.json`:

| Comando | Archivo de config | Motor local |
|---------|-------------------|-------------|
| `ocv`, `opencode` | `opencode.json` | ❌ ninguno (usar `STRATA=1 ocv` para el motor local) |
| `ocv-local`, `opencode-local` | `opencode-local.json` | **Strata** `:8090` (modelo local por defecto) |
| `ocv-cloud`, `opencode-cloud` | `opencode-cloud.json` | ❌ NO carga modelo (`SKIP_LMSTUDIO=1`) |

En cloud: agente local desactivado (`agents.local.disabled`), el agente oculto `title` apunta a la nube (`agents.title.model` = `opencode-go/deepseek-v4.1-flash`) y los providers LM Studio/local están bloqueados con `policies` (`action: provider.use` → `effect: deny`). El antiguo `switch-mcp-profile.sh` está **ELIMINADO** desde el 18/08/2026.

### Proveedor NVIDIA: ranking y metodología

AGENTS.md incluye la metodología (05/09/2026) para verificar/actualizar el whitelist NVIDIA:
catálogo real vía `GET /v1/models` (el catálogo `models.dev` está desactualizado) → HTTP 200 real
→ velocidad (≥ 10 tok/s) → **tool calling obligatorio** → reintentos de 429/500/503. Detalle
completo en [04-perfiles-opencode-json.md](04-perfiles-opencode-json.md) y en el grafo de memoria.

### Iniciar LM Studio manualmente

```bash
bash /home/antonio/.config/opencode/start-lmstudio.sh      # servidor + modelo + proxy
bash /home/antonio/.config/opencode/start-lmstudio-server.sh  # solo servidor + proxy
```

### Liberar VRAM

Si el modelo se satura, usar:

```bash
/home/antonio/.lmstudio/bin/lms unload --all
```

### Tokens/s (todas las fuentes, sección 4)

#### En la TUI — barra lateral (`plugins/sidebar-mimo/tui.tsx`, V2, 16/09/2026)

La barra lateral (Ctrl+X → B) muestra en el bloque **Context** el nº de tokens, el
% usado, el límite del modelo, los t/s de la última respuesta y el coste; debajo,
**Directorio de trabajo** e **Instrucciones**, y la **versión** al final. Funciona
para TODOS los providers.
(En `cli.json` se desactivan `-opencode.sidebar.context` y `-opencode.sidebar.footer`.)

#### Proxy local (puerto 4001)

El proxy `lmstudio-proxy.py` (versión con métricas, 05/09/2026) reenvía a LM
Studio y además:
- Registra métricas por request en `data/metrics.json` (`METRICS_EXPORT_PATH`).
- Inyecta `stats.tokens_per_second` en respuestas no-streaming.

#### Dashboard web (puerto 4200)

`lmstudio-metrics-server.py` sirve en `http://localhost:4200` el histórico de
velocidad, tokens y peticiones del proxy local. Datos crudos en `/api/metrics`.

Método rápido por terminal:

```bash
curl -s http://localhost:4001/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"qwen3.8-9b","messages":[{"role":"user","content":"hola"}]}' | \
  python3 -c "import json,sys; d=json.load(sys.stdin); u=d['usage']; s=d.get('stats',{}); print(f\"Prompt: {u['prompt_tokens']} tok\\nGenerados: {u['completion_tokens']} tok\\nVelocidad: {s.get('tokens_per_second','N/A')} tok/s\")"
```

---

## Sección 5: CHECKLIST

### Contenido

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
| ¿Tiempo con AEMET? | Es la fuente oficial del clima (wttr.in como respaldo) |
| ¿Herramienta directa? | La regla de ORO: actuar, no narrar |

---

## Cómo interpretar las reglas

### Prioridad

1. **OBLIGATORIO / APLICAR SIEMPRE** → Reglas inquebrantables
2. **IMPORTANTE** → Deben cumplirse siempre que apliquen
3. **Sin marcador** → Directrices generales

### Modificaciones futuras

Si quieres modificar AGENTS.md:

1. Edita `~/.config/opencode/AGENTS.md`
2. **Copia** a `~/Config/opencode/AGENTS.md` (sincronización)
3. **Actualiza** `setup-opencode-completo.sh` para que incluya los cambios
4. **Regenera** backup: `bash ~/.config/opencode/backup-completo.sh`

### Notas sobre el "locucionero"

El término aparece en la sección «Formato» (línea 36 el 16/12/2026):
> "Mi locucionero filtra estos iconos automáticamente antes del TTS, sin necesidad de configuración extra"

Es una **nota para Antonio** (no para el asistente). Le indica que puede usar emojis con libertad porque el sistema de voz los filtra automáticamente. El "locucionero" es el script de locución activo `speak-kokoro-gpu` (~/.local/bin/), que limpia los emojis y caracteres especiales del texto antes de pasarlo a Kokoro v1.0 (el `speak` de edge-tts se mantiene como reserva).
