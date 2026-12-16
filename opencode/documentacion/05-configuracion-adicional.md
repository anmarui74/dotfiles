# ⚙️ Configuración Adicional

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| 🔧 Utilidades | 26/07/2026 · rev. 09/12/2026 | Antonio |

> Variables de entorno, sincronización, systemd y scripts

---

## 📑 Índice


1. [AGENTS.md (reglas de comportamiento)](#agentsmd)
2. [Archivo `.env` (variables de entorno)](#env)
3. [Script de sincronización](#sync-opencode-sh)
4. [Servicios systemd](#servicios-systemd)
5. [Scripts de utilidad](#scripts-de-utilidad)
6. [Multimodal: fotos, vídeo y audio](#multimodal-fotos-vídeo-y-audio)
7. [Prompts personalizados](#prompts-personalizados)
8. [Estructura de directorios](#estructura-de-directorios)

---

## AGENTS.md

### Archivo: `~/.config/opencode/AGENTS.md`

Es el archivo de **instrucciones del sistema** que OpenCode carga al inicio de cada sesión. Contiene **todas las reglas de comportamiento** que el modelo debe seguir.

### Secciones principales

#### 🚫 Git: nunca commit ni push

```
- El agente NO ejecuta git commit ni git push (ni dotfiles ni ningún repo)
- Sí puede editar archivos y dejar la copia de dotfiles generada por el backup
- Los commits y pushes los hace SIEMPRE Antonio a mano
```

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

El `locucionero` es un filtro que elimina los emojis del texto antes de pasarlo al TTS, para que no los lea en voz alta. El TTS del plugin de voz es hoy **Kokoro** (`speak-kokoro-gpu`, GPU); `edge-tts` (`speak`) es el respaldo.

#### 🌤️ Consultar el tiempo

```
- Usar la API oficial de AEMET OpenData (predeterminada) con curl
- ID de Pechina: 04074 · api_key en $AEMET_API_KEY (.env)
- Respaldo si AEMET falla: https://wttr.in/{ciudad}?format=j1&m&lang=es
```

#### 💻 Consultar hardware

```
- Leer ~/.config/opencode/data/hardware/index.json
- NO ejecutar comandos de detección (inxi, lspci, dmidecode)
```

#### 🔧 Uso de herramientas

```
- USA LA HERRAMIENTA directamente
- NO describas lo que harías — hazlo
- NO digas "voy a leer" sin llamar a la herramienta
```

#### 🛠️ Elevación de privilegios

```
- El AGENTE nunca usa sudo (no tiene terminal interactiva): usa SIEMPRE pkexec (ventana gráfica)
- Los scripts que Antonio ejecuta en SU terminal SÍ pueden usar sudo
```

#### 🔄 Sincronización con Config/opencode

```
- ~/.config/opencode/ es la configuración ACTIVA
- ~/Config/opencode/ es la copia de SEGURIDAD
- Al modificar algo: copiar a Config/opencode/
- Actualizar scripts de instalación si es necesario
- Ejecutar backup-completo.sh para regenerar tarball y verificar los manuales
```

#### 💾 Persistencia y recuperación

```
- .env contiene variables sensibles (cargar con set -a; source .env; set +a)
- init-opencode.sh verifica todo tras reinicio (manual; desde el 25/10/2026 solo la unidad
  `opencode-serve` arranca sola al encender, y LM Studio **nunca** arranca por defecto)
- Backups del grafo de memoria en Config/opencode/backups/ (1 copia por día)
- Los backups se conservan 30 días con poda diaria (último tarball y última copia del grafo de cada día)
```

> 📌 **Actualizado (16/12/2026):** al encender arrancan **`opencode-serve.service`, `opencode-go-proxy.service` y `sync-obsidian.path`**, más los timers de mantenimiento (`opencode-sync.timer`, `check-nvidia-whitelist.timer`, `check-mega-pr.timer`). Ningún motor local (Strata, LM Studio, llama.cpp) arranca solo.

#### 🖥️ PWAs (Progressive Web Apps)

```
- Para abrir: buscar .desktop en /home/antonio/Escritorio
- Para cerrar: curl a localhost:9222 o pkill chrome
```

#### 📋 Checklist antes de responder

```
- ¿Respuesta en español?
- ¿Fecha/hora en formato España?
- ¿Decimales con coma?
- ¿He usado la herramienta directamente?
```

---

## `.env`

### Archivo: `~/.config/opencode/.env`

```bash
# ─── Context7 (documentación) ───
MCP_CONTEXT7_URL=https://mcp.context7.com/mcp

# ─── Chrome Debug (PWAs) ───
CHROME_DEBUG_PROFILE=/tmp/chrome-debug-profile
REMOTE_DEBUGGING_PORT=9222

# ─── Web / Fetch ───
USER_AGENT="Mozilla/5.0 (compatible; OpenCode-Bot)"
MAX_SEARCH_RESULTS=8
TIMEOUT_SECONDS=120
USER_PREFER_MARKDOWN_TABLES=true

# ─── Memoria persistente ───
MEMORY_FILE_PATH=/home/antonio/.config/opencode/data/memory/memory.jsonl
MEMORY_BACKUP_ENABLED=true
MEMORY_BACKUP_PATH=/home/antonio/Config/opencode/backups/mcp-memory-backup-$(date '+%Y-%m-%d_%H%M').jsonl

# ─── Logging / métricas ───
LOG_FILE=/home/antonio/.config/opencode/data/init.log
LOG_RETENTION_DAYS=30
AUDIT_ENABLED=true
ENABLE_METRICS=true
METRICS_EXPORT_PATH=/home/antonio/.config/opencode/data/metrics.json

# ─── Hardware ───
HARDWARE_INDEX_PATH=/home/antonio/.config/opencode/data/hardware/index.json

# ─── AEMET (tiempo) ───
AEMET_API_KEY=********   # clave real en el .env activo (no se documenta)

# ─── OpenCode Go (solo plugin IA de OnlyOffice) ───
OPENCODE_GO_ONLYOFFICE_KEY=********   # clave dedicada renovada el 16/12/2026; la usa opencode-go-proxy.py (4002)
```

> 📌 Las antiguas variables `OLLAMA_API_KEY` y `OLLAMA_PROXY_PORT` se **retiraron** del `.env`
> al abandonar Ollama (sustituido por LM Studio). El 24/10/2026 se retiró también
> `MEMORY_DATA_DIR`: no la usaba nadie y confundía frente a `MEMORY_FILE_PATH`, que es la
> que lee el servidor MCP memory.

### Explicación de cada variable

| Variable | Valor | Propósito |
|----------|-------|-----------|
| `MCP_CONTEXT7_URL` | `https://mcp.context7.com/mcp` | Endpoint del servidor MCP de documentación |
| `CHROME_DEBUG_PROFILE` | `/tmp/chrome-debug-profile` | Perfil temporal de Chrome para depuración de PWAs |
| `REMOTE_DEBUGGING_PORT` | `9222` | Puerto de depuración remota de Chrome |
| `USER_AGENT` | `Mozilla/5.0 (compatible; OpenCode-Bot)` | User-Agent para peticiones web |
| `MAX_SEARCH_RESULTS` | `8` | Máximo de resultados de búsqueda |
| `TIMEOUT_SECONDS` | `120` | Timeout para peticiones web |
| `USER_PREFER_MARKDOWN_TABLES` | `true` | Fuerza tablas Markdown nativas en las respuestas |
| `MEMORY_FILE_PATH` | `~/.config/opencode/data/memory/memory.jsonl` | **Ruta del archivo del grafo que usa el servidor MCP memory** (vía `environment` en `mcp.memory` de `opencode.json`; los perfiles lo heredan) |
| `MEMORY_BACKUP_ENABLED` | `true` | Activa backups automáticos del grafo |
| `MEMORY_BACKUP_PATH` | `Config/opencode/backups/...` | Ruta de los backups del grafo |
| `LOG_FILE` | `data/init.log` | Archivo de log de inicialización |
| `LOG_RETENTION_DAYS` | `30` | Días de retención de logs, tarballs y copias del grafo (backup) |
| `AUDIT_ENABLED` | `true` | Auditoría de actividad |
| `ENABLE_METRICS` | `true` | Métricas de tokens/s (proxy LM Studio, activado 05/09/2026) |
| `METRICS_EXPORT_PATH` | `data/metrics.json` | Ruta de exportación de métricas del proxy |
| `HARDWARE_INDEX_PATH` | `data/hardware/index.json` | Ruta al índice de hardware |
| `AEMET_API_KEY` | (clave privada) | API key de AEMET OpenData para el tiempo (ID Pechina `04074`) |
| `OPENCODE_GO_ONLYOFFICE_KEY` | (clave privada) | API key de **OpenCode Go** exclusiva para el AI agent de ONLYOFFICE, **renovada el 16/12/2026** (la anterior caducó). La usa `opencode-go-proxy.py` (4002) con prioridad sobre `auth.json`. Si caduca, regenerar en el [console](https://opencode.ai/console) y actualizar `.env` |

### Cargar el .env

```bash
set -a; source /home/antonio/.config/opencode/.env; set +a
```

---

## `sync-opencode.sh`

### Archivo: `~/.config/opencode/sync-opencode.sh`

### ¿Qué hace?

1. **Sincroniza** la configuración de `~/.config/opencode/` → `~/Config/opencode/sesion-opencode/`
2. **Espeja** los manuales en el vault de **Obsidian** ejecutando `sync-obsidian.sh --quiet` (paso `1b`; ver [Sync con Obsidian](#sync-obsidian-sh))
4. Copia archivos individuales (JSON, scripts, `.env`) al directorio de sesión
5. Copia directorios: `commands/`, `prompts/`, `skills/`, `skills-disabled/`, `plugins/`, plugin de voz (más `cli.json`)
6. Sincroniza los **manuales** de `~/.config/opencode/documentacion/` → `~/Config/opencode/documentacion/` y `AGENTS.md` a la raíz de `~/Config/opencode/` (regla: los manuales viven SOLO en las carpetas `documentacion/` de la config activa y del backup; `sesion-opencode/` es solo configuración/scripts)
7. **Regenera** el tarball de backup ejecutando `backup-opencode.sh`

> 📌 El backup completo se genera en `~/Config/opencode/backups/opencode/` con retención de 30 días y poda de 1 tarball por día; las copias del grafo (`~/Config/opencode/backups/mcp-memory-backup-*.jsonl`) siguen la misma retención y poda de 1 copia por día.
>
> 🔑 Desde el **05/09/2026** el backup incluye además `auth.json` (credenciales de proveedores NVIDIA `nvapi-*` y OpenCode GO `sk-*`) en `credenciales/auth.json` dentro del tarball, y el `restore.sh` lo restaura a `~/.local/share/opencode/auth.json`. Sin él, los agentes en la nube no funcionan tras reinstalar.
>
> 💡 **Nota histórica (10/08/2026):** entonces el backup automático ejecutaba `backup-opencode.sh` con verificación (`check-setup-completo.sh`). **Desde el 13/12/2026** el ciclo automático llama a `backup-opencode.sh --simple`, que **no** verifica ni re-embebe; la verificación completa y el re-embebido son exclusivos de `backup-completo.sh`.

### ¿Cuándo se ejecuta?

- Automáticamente cada **30 minutos** vía systemd timer (cambió de 2 min a 30 min el 10/08/2026)
- También se puede ejecutar manualmente

### Lock file

Usa `/tmp/opencode-sync.lock` para evitar ejecuciones simultáneas.

> 🔁 **Desde el 13/12/2026 el ciclo automático es simple:** el timer llama a
> `backup-opencode.sh --simple`, que sincroniza, genera tarball y copia en dotfiles **sin
> verificar el setup ni re-embeder heredocs**. Así no se bloquea si estás editando la
> configuración; la verificación completa la hace `backup-completo.sh`.

> ⚠️ **Consejo:** al hacer un backup manual, conviene parar el timer primero para evitar que el sync (cada 30 min) interfiera copiando archivos durante el proceso:
> ```bash
> systemctl --user stop opencode-sync.timer
> bash ~/.config/opencode/backup-completo.sh
> systemctl --user start opencode-sync.timer
> ```

---

## Servicios systemd

### `init-opencode.service`

**Archivo activo:** `~/.config/systemd/user/init-opencode.service` (embebido en `setup-opencode-completo.sh`, heredoc `INITSEOF`; no hay copia suelta en `~/Config/opencode/`)

```ini
[Unit]
Description=OpenCode init: LM Studio + modelo 80K + proxy
After=network.target
StartLimitIntervalSec=0

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/home/antonio/.config/opencode/init-opencode.sh
StandardOutput=append:/home/antonio/.config/opencode/data/init.log
StandardError=append:/home/antonio/.config/opencode/data/init.log

[Install]
WantedBy=default.target
```

**Propósito:** Arranca LM Studio, carga el modelo con 80K de contexto e inicia el proxy al iniciar sesión.

> ⚠️ **Estado actual (rev. 16/11/2026): DESHABILITADO.** Ya no hay carga de LM Studio al
> arranque. **LM Studio solo se levanta bajo petición** de Antonio: `LMSTUDIO=1 ocv`
> o `bash ~/.config/opencode/start-lmstudio.sh` (idempotente, para Strata si
> está en pie). No es necesario habilitar `init-opencode.service`.

### 🔌 Unidades de usuario (estado verificado el 16/11/2026)

Solo las unidades de OpenCode con `enabled` y los timers de mantenimiento arrancan con el equipo
(`Linger=yes`, sin login gráfico). **LM Studio está deshabilitado a propósito.**

| Unidad | Habilitada | Estado real | Función |
|--------|-----------|-------------|---------|
| `opencode-serve.service` | ✅ | ✅ activa | Servidor de OpenCode V2 (TUI, web y API en `:49374`) |
| `opencode-go-proxy.service` | ✅ | ✅ activa | Proxy `:4002` para el plugin IA de ONLYOFFICE |
| `lm-studio-app.service` | ❌ disabled | ⏹️ parada | App/daemon de LM Studio. **No arranca por defecto** |
| `lmstudio-proxy.service` | ❌ disabled | ⏹️ parada | Proxy `:4001`. Ya no lleva `Wants=lm-studio-app.service` |
| `lm-studio-gui.service` | ❌ static | ⏹️ parada | LM Studio **con ventana** (sirve el API en `:1234`); se lanza a mano |
| `qwen-model-load.service` | ❌ disabled | ⏹️ parada | El 9B. Sale sin hacer nada si LM Studio no está o si Strata ocupa la VRAM; reintenta ante `ETXTBSY` |
| `lm-studio-watchdog.timer` + `.service` | ❌ disabled | ⏹️ parado | Sin LM Studio permanente no hay nada que vigilar |
| `sync-obsidian.path` + `.service` | ✅ (path) | ✅ esperando | Espeja los manuales en el vault al guardarlos |
| `opencode-sync.timer` + `.service` | ✅ (timer) | ✅ cada 30 min | Sync + backup automático |
| `check-nvidia-whitelist.timer` | ✅ (timer) | ✅ días 1 y 16 | Verifica el whitelist NVIDIA |
| `check-mega-pr.timer` | ✅ (timer) | ✅ diario | Estado del PR de MEGAsync |
| `strata.service` | ❌ disabled | ⏹️ parado (bajo demanda) | Strata `:8090` (~52 GB de RAM). Se arranca con `STRATA=1` o `ocv-local` |
| `qwen-flash-next.service` | ❌ disabled | ⏹️ parado | llama.cpp `:1919` (~40 GB). Respaldo manual (`qwen-flash`) |
| `init-opencode.service` | ❌ disabled | ⏹️ parado | Arranque antiguo (sustituido por `opencode-serve` + el lanzador) |

- **Acceso desde el móvil:** `/usr/bin/opencode pair --url http://192.168.31.112:49374` (usar la
  ruta directa: el lanzador `~/.local/bin/opencode` reenvía argumentos `"$@"`).
- **Strata y llama.cpp** no se habilitan a propósito por RAM (~52 GB y ~40 GB). Desde el
  16/11/2026 **ningún motor se arranca solo**: Strata se pide con `STRATA=1` (y `ocv-local`
  ya lo hace), y `ocv`/`opencode` abren la TUI sin cargar nada
  (ver [`11-qwen-flash-next-local.md`](11-qwen-flash-next-local.md#arranque-bajo-petición-16112026)).
- ⚠️ **Conflicto de VRAM:** el 9B y Strata no caben juntos (Strata usa ~15,6 GB de 16 y
  deja ~400 MB; el 9B falla con `unable to allocate CUDA0 buffer`). Por eso `start-lmstudio.sh`
  para Strata antes de cargar el 9B (`LMSTUDIO_KEEP_STRATA=1` para impedirlo).
- 📖 Manual completo: `13-acceso-movil-servicios.md`.

### `opencode-sync.service`

**Archivo:** `~/.config/systemd/user/opencode-sync.service`

```ini
[Unit]
Description=OpenCode sync: .config -> Config + backup
After=network.target
# El ciclo sync+backup es silencioso: si muere, avisa por escritorio.
OnFailure=notify-failure@%N.service

[Service]
Type=oneshot
ExecStart=/home/antonio/.config/opencode/sync-opencode.sh --quiet
StandardOutput=journal
StandardError=journal
```

### `opencode-sync.timer`

**Archivo:** `~/.config/systemd/user/opencode-sync.timer`

```ini
[Timer]
OnBootSec=5min
OnUnitActiveSec=30min
Unit=opencode-sync.service
```

**Propósito:** Ejecuta la sincronización cada 30 minutos (cambiado de 2 min a 30 min el 10/08/2026).

### `opencode-go-proxy.service` (22/10/2026)

**Archivo:** `~/.config/systemd/user/opencode-go-proxy.service`

```ini
[Unit]
Description=Proxy local OpenCode Go (OpenAI-compatible) para el plugin IA de OnlyOffice
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 %h/.config/opencode/opencode-go-proxy.py 4002
Restart=always
RestartSec=5
StandardOutput=append:%h/.config/opencode/data/opencode-go-proxy.log
StandardError=append:%h/.config/opencode/data/opencode-go-proxy.log

[Install]
WantedBy=default.target
```

**Propósito:** mantiene disponible el proxy de OpenCode Go (puerto **4002**) para el
AI agent de ONLYOFFICE, sin depender de tener OpenCode abierto. Arranca con la
sesión y se reinicia solo. Manual completo en `10-onlyoffice-ia-opencode-go.md`.


### `check-opencode-fix.timer` — RETIRADO (12/10/2026)

> 🗑️ El vigilante `check-fix.sh` + `check-opencode-fix.service`/`.timer` se **retiraron el 12/10/2026**.
> El issue [#39164](https://github.com/anomalyco/opencode/issues/39164) (tools vacías en modelos locales
> OpenAI-compatible) quedó **CERRADO el 11/10/2026**, pero como **"not_planned"**: fue un cierre masivo de
> issues de la **V1** al salir la V2, **no** porque se arreglara. El bug era de OpenCode 1.x; en V2 el
> tool calling local funciona. No queda nada que vigilar.

### `check-timeline-fix.timer` — RETIRADO (12/10/2026)

> 🗑️ El vigilante `check-timeline-fix.sh` + `check-timeline-fix.service`/`.timer` se **retiraron el 12/10/2026**.
> El PR #26861 (fix del timeline TUI) quedó **cerrado sin mergear el 10/10/2026** → no hay nada que vigilar.
> `timeline-completo` sigue siendo necesario.

### `check-nvidia-whitelist.timer`

**Archivos:**
- `~/.config/systemd/user/check-nvidia-whitelist.service`
- `~/.config/systemd/user/check-nvidia-whitelist.timer`

Mismo patrón: los **días 1 y 16 de cada mes** a las 10:00 (con retardo aleatorio de 30 min) ejecuta `check-nvidia-whitelist.sh` para verificar/actualizar el whitelist de modelos NVIDIA.

### `check-mega-pr.timer` (10/10/2026)

**Archivos:**
- `~/.config/systemd/user/check-mega-pr.service`
- `~/.config/systemd/user/check-mega-pr.timer`

Mismo patrón: **a diario a las 10:00** (retardo aleatorio de 10 min) ejecuta `check-mega-pr.sh`, que vigila el **Pull Request #1174** del proyecto oficial de MEGA (`meganz/MEGAsync`, fix de los iconos de estado de MEGAsync en Nautilus 51+). Avisa (log + notificación) si el PR se **mergea**, se **cierra** o hay **comentarios/reviews nuevos**.

> 💡 No es una utilidad de OpenCode en sí, pero vive en `~/.config/opencode/` y forma parte del backup. El parche y su documentación completa están en `~/.local/share/mega-nautilus-fix/LEEME.md`.

### `notify-failure@.service` (24/10/2026) — aviso de fallo

**Archivo:** `~/.config/systemd/user/notify-failure@.service` (plantilla instanciada)

Unidad **transversal**: la usan `check-nvidia-whitelist.service`, `check-mega-pr.service` y
`opencode-sync.service` mediante `OnFailure=notify-failure@%N.service`. Si la unidad falla,
lanza un `notify-send` crítico con el nombre de la unidad que falló.

```ini
[Unit]
Description=Aviso de escritorio cuando falla una unidad de OpenCode (%i)

[Service]
Type=oneshot
ExecStart=/bin/bash -c '/usr/bin/notify-send -u critical "OpenCode: fallo en %i" "La unidad %i no terminó bien. Revisa: journalctl --user -u %i.service" 2>/dev/null || true'
```

> ⚠️ **`NotifyOnFailure=` NO existe en systemd** (probado con systemd 262:
> `Unknown key 'NotifyOnFailure' in section [Unit], ignoring`). El mecanismo correcto es
> `OnFailure=` + esta plantilla. Verificado el 24/10/2026 con una unit de prueba que falla:
> `test-fallo.service` → `Result=exit-code` y el notificador → `Result=success`.

### `btrfs-scrub.timer` (11/10/2026) — unidad de **SISTEMA** (root)

**Archivos (root):** `/etc/systemd/system/btrfs-scrub.service` · `/etc/systemd/system/btrfs-scrub.timer`

Verificación **mensual de integridad** del btrfs raíz (scrub). A diferencia de los demás, es una **unidad de sistema** (no de usuario), porque el scrub necesita privilegios de root.

```ini
# btrfs-scrub.service
[Unit]
Description=btrfs scrub de la raiz (verificacion de integridad)
After=local-fs.target

[Service]
Type=oneshot
ExecStart=/usr/bin/btrfs scrub start -B /
Nice=19
IOSchedulingClass=idle
StandardOutput=append:/home/antonio/.config/opencode/data/btrfs-scrub.log
StandardError=append:/home/antonio/.config/opencode/data/btrfs-scrub.log
```

```ini
# btrfs-scrub.timer
[Timer]
OnCalendar=*-*-1 04:00:00
RandomizedDelaySec=30m
Persistent=true
```

- **Cadencia:** día **1 de cada mes a las 04:00** (+ retardo aleatorio 30 min). `Persistent=true` lo recupera si el equipo estaba apagado.
- **Log:** `data/btrfs-scrub.log` (propiedad de root; legible). Estado en vivo: `sudo btrfs scrub status /`.
- **Primer scrub:** manual el **11/10/2026** (386,83 GiB, 1 m 31 s, 4,25 GiB/s, **sin errores**).
- Instalar/reinstalar (root): escribir ambos ficheros en `/etc/systemd/system/` y `sudo systemctl enable --now btrfs-scrub.timer`.
- ⚠️ **No** va embebida en `setup-opencode-completo.sh` (que solo gestiona la config de usuario y `~/.config/systemd/user/`); se recrea con los dos ficheros de arriba.

### Gestión de servicios

```bash
# Ver estado
systemctl --user status init-opencode.service
systemctl --user status opencode-sync.timer
systemctl --user status sync-obsidian.path
systemctl --user status check-mega-pr.timer

# Activar
systemctl --user enable init-opencode.service
systemctl --user enable opencode-sync.timer
systemctl --user enable --now sync-obsidian.path

# Desactivar
systemctl --user disable opencode-sync.timer

# Ejecutar manualmente
systemctl --user start init-opencode.service
systemctl --user start check-mega-pr.service
systemctl --user start sync-obsidian.service
```

> 🔧 La unidad **`btrfs-scrub`** es de **sistema** (root), no de usuario:
> ```bash
> systemctl list-timers btrfs-scrub.timer
> sudo systemctl start btrfs-scrub.service       # prueba manual
> sudo journalctl -u btrfs-scrub.service -n 20   # o ver data/btrfs-scrub.log
> ```

---

## Multimodal: fotos, vídeo y audio

> 📌 Verificado el 16/11/2026 contra el catálogo real de OpenCode Go (`GET /api/model`) y con
> pruebas de imagen, vídeo y audio. Los precios son los del proveedor, en **USD por millón de tokens**.

**OpenCode 2.3.0 solo adjuntaba imágenes.** Entonces el vídeo y el audio se guardaban en el
mensaje pero no llegaban al modelo, aunque el modelo los soportara (se comprobó el 16/11/2026 con
`--file` y por API). **Desde 2.4.3 (vigente en 2.5.1) el agente multimodal ya los procesa**: su descripción
dice «audio y vídeo confirmados» y su prompt le indica tratar los vídeos «como tiras de fotogramas»
y el audio «como transcripción». Las imágenes siempre han llegado.

### Modelos de OpenCode Go con vídeo y/o audio

| Modelo | Entrada | Precio in/out ($/M) | Contexto | Nota |
|---|---|---|---|---|
| `mimo-v2.6-flash` | texto + imagen + **audio** + **vídeo** | **0,14 / 0,28** | 1M | ✅ **recomendado**: el más barato que cubre todo |
| `mimo-v2.6-pro` | texto + imagen + audio + vídeo | 0,435 / 0,87 | 1M | misma cobertura, más calidad |
| `gemini-4-argon` | texto + imagen + audio + vídeo + PDF | 2,00 / 10,00 | 1M | el más capaz y el más caro |
| `muse-spark-1.3` / `1.2` | texto + imagen + audio + vídeo + PDF | 0,10 / 0,20 | 1M | ⛔ exige aceptar entrenamiento con tus datos |
| `qwen3.8-flash` | texto + imagen + vídeo | 0,15 / 0,47 | 1M | sin audio |
| `glm-5.3-flash` | texto + imagen + vídeo | 0,15 / 0,50 | 1M | sin audio |
| `minimax-m3.1-flash` | texto + imagen + vídeo | 0,15 / 0,60 | 1M | sin audio |
| `deepseek-v4.1-flash` | texto + **solo imagen** | 0,15 / 0,60 | 1M | ❌ sin audio ni vídeo |

Notas:

- `mimo-v2.5` está **deprecado**; usar `mimo-v2.6-flash`.
- `muse-spark` está bloqueado hasta activar «Allow paid endpoints that train on request data»
  en la consola de OpenCode: implica que tus peticiones se usan para entrenar.
- El agente `multimodal` de `opencode.json` usa `opencode-go/mimo-v2.6-flash`.

### `ver-video` — ver un vídeo en OpenCode

**Archivo:** `~/.local/bin/ver-video`

Como OpenCode no adjunta vídeo, el script lo convierte en algo que sí se puede adjuntar:

1. Extrae N fotogramas repartidos por todo el vídeo (`ffmpeg`).
2. Los monta en una sola imagen con ImageMagick (`montage`).
3. Opcionalmente extrae el audio y lo transcribe con `whisper-cli` (GPU por defecto; CPU si
   Strata/LM Studio ocupan la VRAM).
4. Opcionalmente pregunta al modelo con `opencode run` (sin arrancar motores locales:
   `SKIP_LMSTUDIO=1 SKIP_STRATA=1`).

```bash
ver-video video.mp4                                  # solo la tira de fotogramas
ver-video -a video.mp4                               # + transcripción del audio
ver-video -p "¿Qué pasa en el vídeo?" video.mp4      # + pregunta al modelo
ver-video -n 9 -w 640 -a -p "Resume" video.mp4       # 9 fotogramas, 640 px, audio y resumen
```

| Opción | Descripción |
|---|---|
| `-n N` | fotogramas a extraer (def. 6) |
| `-w PX` | ancho de cada fotograma (def. 480) |
| `-o RUTA` | imagen de salida (def. `/tmp/opencode/ver-video/<nombre>-<fecha>.png`) |
| `-a` | extrae el audio y lo transcribe con whisper |
| `-m MODELO` | modelo de OpenCode (def. `opencode-go/mimo-v2.6-flash`) |
| `-p TEXTO` | pregunta al modelo adjuntando la tira |

Dependencias: `ffmpeg`/`ffprobe`, ImageMagick y (para `-a`) `whisper-cli` con su modelo.

Salida de ejemplo con `-a -p`:

```text
🎞️  Vídeo: video-con-audio.mp4
⏱️  Duración: 3.0 s
🖼️  Tira de fotogramas: /tmp/opencode/ver-video/video-con-audio-20261116-130142.png (4 de 4)
📝 Audio: En el video se ve una gallina cruzando la carretera.
🤖 Preguntando a opencode-go/mimo-v2.6-flash…
```

### Audio en OpenCode

El plugin de voz (`03-configuracion-voz.md`) ya transcribe audio con `whisper-cli` y lo pega en
el prompt como texto: es la vía práctica para «hablarle» a OpenCode. Para audio ya grabado,
`ver-video -a` también lo transcribe. El envío de audio nativo al modelo solo funciona por API
(`input_audio` con MP3 en `mimo-v2.6-flash`).

---

## Scripts de utilidad

### `configurar-perfiles-zsh.sh`

**Archivo:** `~/.config/opencode/configurar-perfiles-zsh.sh`

Añade o actualiza en `~/.zshrc` las funciones de perfil de OpenCode, dentro de un bloque
marcado (`# >>> opencode perfiles locales >>>` … `# <<< opencode perfiles locales <<<`):

| Función | Perfil | Motor local |
|---|---|---|
| `ocv-local`, `opencode-local` | `opencode-local.json` | **Strata** `:8090` (`STRATA=1`) |
| `ocv-cloud`, `opencode-cloud` | `opencode-cloud.json` | ninguno (`SKIP_LMSTUDIO=1`) |

- **Idempotente:** si el bloque existe lo reemplaza; si no, lo añade al final. No toca `ocv` ni el resto del archivo.
- Hace copia `~/.zshrc.bak-<fecha>` antes de escribir.
- Verificación: `bash ~/.config/opencode/configurar-perfiles-zsh.sh --check` (sale con código 2 si falta o está desfasado).
- Lo ejecutan el instalador (`setup-opencode-completo.sh`, paso 12b) y `bootstrap-ocv.sh` (paso 6d).

### `hardware-query.sh` + `hardware-query.py`

**Archivos:** `~/.config/opencode/hardware-query.sh` (wrapper) y `~/.config/opencode/hardware-query.py` (motor Python)

Consulta rápida de información del hardware:

```bash
source ~/.config/opencode/hardware-query.sh && hw_query <campo>
```

Campos: `status`, `cpu`, `gpu`, `ram`, `motherboard`, `wifi`, `bluetooth`, `all` (o cualquier clave del índice).

El `.sh` es un wrapper fino que delega en `hardware-query.py` (motor Python robusto con `argparse`-free, JSON manejado con `json.dumps`, sin quoting frágil). Lee del archivo JSON `data/hardware/index.json`.

**Regenerar el índice (`scan`):**

```bash
python3 ~/.config/opencode/hardware-query.py scan
```

Recolecta 13 secciones (más `meta`): OS, CPU, RAM, placa base, GPU NVIDIA/AMD, monitores, almacenamiento, red, sensores, USB, audio y kernel/boot; y reescribe `data/hardware/index.json`. `meta.generated` y `meta.source` llevan la **fecha real** (dinámicos desde el 22/09/2026; antes `source` estaba fijado a `16/08/2026` por error).

> ⚠️ **`pkexec` y sesión gráfica:** el escaneo usa `dmidecode` vía `pkexec` (ventana de contraseña). Si lo lanza el **agente**, el proceso no hereda la sesión gráfica y `pkexec` falla en silencio, dejando **RAM (DIMMs) y placa base incompletas**. Hay que exportar antes el entorno de GNOME:
> ```bash
> export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/1000/bus"
> export XDG_RUNTIME_DIR="/run/user/1000"
> python3 ~/.config/opencode/hardware-query.py scan
> ```

> **Nota (16/08/2026):** `web-search.sh` fue **eliminado** — no estaba registrado como MCP en ningún perfil y la búsqueda web la cubren el MCP `fetch` y la herramienta integrada de OpenCode.

### `check-fix.sh` — RETIRADO (12/10/2026)

> 🗑️ Eliminado el 12/10/2026 junto con su timer (issue #39164 cerrado como *"not_planned"*; ver la sección de `check-opencode-fix.timer`).

### `check-timeline-fix.sh` — RETIRADO (12/10/2026)

> 🗑️ Eliminado el 12/10/2026 junto con su timer (el PR #26861 se cerró sin mergear el 10/10/2026). Ver la sección de `check-timeline-fix.timer`.

### `check-setup-completo.sh` (10/08/2026)

**Archivo:** `~/.config/opencode/check-setup-completo.sh`

**Verificación OBLIGATORIA del setup antes de cada backup.** Comprueba automáticamente que `setup-opencode-completo.sh` está correcto y completo:

- `bash -n` (sintaxis)
- `shellcheck` (sin errores reales; SC2016 en heredocs = OK)
- **51 heredocs embebidos** comparados uno a uno contra los archivos activos
  (incluye `timeline-completo` y `speak` de `~/.local/bin/`, los plugins de
  `plugins/`, los **13** ficheros systemd —12 unidades y el drop-in
  `opencode-serve.service.d/10-esperar-red.conf`—, incl. `sync-obsidian.service`,
  `sync-obsidian.path`, `lmstudio-proxy.service`, `qwen-model-load.service`, `strata.service`
  y `check-mega-pr.service`/`.timer`, y los manuales de hardware
  `documentacion/hardware-info.md` y `documentacion/README-hardware.md`)
- Estructura completa de pasos (1-19 + sub-pasos `4b`, `14b`, `15b`)
- Comandos necesarios presentes en el sistema

Está **integrado en `backup-opencode.sh`** (sección 0) y se salta con `--simple` (el que usa `sync-opencode.sh` cada 30 min). Se ejecuta con el backup manual, con `backup-opencode.sh` sin flag y en `backup-completo.sh` (paso 2/8); si el setup no está correcto, el backup se ABORTA. No depende de la memoria del asistente — es automático.

### `check-nvidia-whitelist.sh` (05/09/2026)

**Archivo:** `~/.config/opencode/check-nvidia-whitelist.sh` · **Timer:** `check-nvidia-whitelist.timer` (días 1 y 16, 10:00 + retardo aleatorio 30 min)

Verifica el whitelist del proveedor NVIDIA aplicando la metodología completa:

1. Comprueba que los modelos del whitelist dan **HTTP 200 real**; los **410 Gone** se eliminan automáticamente de `opencode.json` (la base). Los perfiles local/cloud ya no llevan copia del whitelist desde el 17/11/2026.
2. Escanea el catálogo real buscando modelos **nuevos** y les aplica velocidad (≥ 10 tok/s) + tool calling.
3. Los que pasan todo quedan como **candidatos** (log + notificación) para revisión manual — no se añaden solos.
4. Reintenta 429/500/503/timeout con margen antes de decidir.

- **Log:** `data/nvidia-whitelist.log` · **Estado:** `data/nvidia-whitelist-state.json`
- **API key:** se lee de `~/.local/share/opencode/auth.json` (clave `nvidia.key`), no está hardcodeada.
- Ejecutar manualmente: `bash ~/.config/opencode/check-nvidia-whitelist.sh`

- **🛡️ Guardia de interrupción (24/10/2026).** La ejecución del **18/10/2026** murió a los 10 s
  tras comprobar solo 5 de 7 modelos: no guardó estado, no escribió la línea de cierre
  `🏁 Verificación completada` y **nadie se enteró** (el estado siguió fechado el 01/10 y el
  servicio no dejó rastro en el journal). Desde el 24/10 el script tiene:
  - un `trap` con `FIN_OK`: cualquier salida no completada se registra como
    «❌ Ejecución INTERRUMPIDA» y manda notificación crítica de escritorio;
  - **aviso de caducidad**: si `ultima_ejecucion` tiene más de 45 días, avisa aunque el
    servicio «termine bien»;
  - la unit lleva `OnFailure=notify-failure@%N.service` (ver servicios systemd).
  - Probado el 24/10/2026: interrupción simulada (`exit 3`) → log + notificación ✅.

### `check-mega-pr.sh` (10/10/2026)

**Archivo:** `~/.config/opencode/check-mega-pr.sh` · **Timer:** `check-mega-pr.timer` (a diario, 10:00 + retardo aleatorio 10 min)

Vigila el **PR #1174** de `meganz/MEGAsync` (fix de los iconos de estado de MEGAsync en Nautilus 51+). Consulta su estado a diario y avisa (log + notificación) si el PR se **mergea**, se **cierra** o hay **comentarios/reviews nuevos**.

- **Log:** `data/mega-pr.log` · **Estado:** `data/mega-pr-state.json`
- Ejecutar manualmente: `bash ~/.config/opencode/check-mega-pr.sh`

### `sync-obsidian.sh` (10/10/2026)

**Archivo:** `~/.config/opencode/sync-obsidian.sh`

Espeja los manuales de `~/.config/opencode/documentacion/*.md` en el **vault de Obsidian** (`~/MEGA/Obsidian/armarui74/OpenCode/`), aplicando la transformación del vault: **línea en blanco inicial + reescritura de enlaces** (`archivo.md` → `💻 Título.md`, con los espacios como `%20`).

Se ejecuta **automáticamente** por dos vías (y también de forma manual):

1. **⚡ Inmediato al editar:** la unidad `sync-obsidian.path` (systemd de usuario) vigila `~/.config/opencode/documentacion/` y, en cuanto cambia un manual, dispara `sync-obsidian.service` (que ejecuta `sync-obsidian.sh --quiet`).
2. **🕐 Periódico (red de seguridad):** al final de `sync-opencode.sh`, cada 30 min vía el timer `opencode-sync.timer`.

- Modos manuales: sin argumentos (aplica), `--check` (solo comprueba; sale con código 1 si hay desfases), `--quiet` (salida mínima, para systemd).
- Vault alternativo: `OBSIDIAN_VAULT=/ruta/a/la/carpeta bash sync-obsidian.sh`.
- **Log:** `data/sync-obsidian.log`.
- Unidades systemd: `~/.config/systemd/user/sync-obsidian.service` · `sync-obsidian.path` (habilitada con `systemctl --user enable --now sync-obsidian.path`).
- Ejecutar manualmente: `bash ~/.config/opencode/sync-obsidian.sh`

### `setup-lmstudio-models.sh`

**Archivo:** `~/.config/opencode/setup-lmstudio-models.sh`

Verifica qué modelos están disponibles en LM Studio.

### `lmstudio-proxy.py` (con métricas, 05/09/2026)

**Archivo:** `~/.config/opencode/lmstudio-proxy.py`

Proxy OpenCode ↔ LM Studio (puerto 4001). Además de reenviar las peticiones:
- **Registra métricas por request** en `data/metrics.json` (definido en `METRICS_EXPORT_PATH` del `.env`, activado con `ENABLE_METRICS=true`): timestamp, modelo, tokens in/out, tiempo y **tokens/s**.
- **Inyecta `stats.tokens_per_second`** en respuestas no-streaming (las streaming estiman tokens con chars/4 porque LM Studio no reporta usage en SSE).

### `mcp-fetch-fix.js` (proxy del MCP fetch)

**Archivo:** `~/.config/opencode/mcp-fetch-fix.js` · **Se usa desde** `mcp.servers.fetch` en `opencode.json`

El servidor upstream (`mcp-fetch-server`) declara la capability `resources` en el handshake de
`initialize` pero no implementa `resources/list`: responde `-32601` y OpenCode registraba
«failed to get resources» en cada arranque. El proxy reenvía todo el protocolo tal cual y
**elimina solo la clave `resources`** del `initialize`, conservando las 6 tools
(`fetch_html`, `fetch_markdown`, `fetch_txt`, `fetch_json`, `fetch_readable`,
`fetch_youtube_transcript`).

> 🔒 **Versión fijada (24/10/2026):** se lanza con `npx -y mcp-fetch-server@1.1.2`. Antes iba
> sin versión: un cambio en npm o una caché vacía podía impedir el arranque del MCP y el fallo
> era silencioso. Si se actualiza a propósito, cambiar la versión aquí y en el heredoc del setup.

### `opencode-go-proxy.py` (22/10/2026)

**Archivo:** `~/.config/opencode/opencode-go-proxy.py`

Proxy OpenAI-compatible (puerto **4002**) hacia OpenCode Go. Resuelve el error
`HTTP 400 MissingSessionID`, porque añade lo que la app cliente no puede enviar:

- `Authorization: Bearer` con la clave de `.env` (`OPENCODE_GO_ONLYOFFICE_KEY`, renovada el 16/12/2026 y activa) si existe; si no, con la `opencode-go` de `auth.json`.
- **`x-opencode-session`** estable (UUID por proceso), obligatoria en Go.
- `User-Agent` propio, como exige la documentación de Go.
- **CORS completo**: refleja el `Origin`, `Allow-Credentials`, `Allow-Headers`
  (reflejando lo pedido) y **`Access-Control-Allow-Private-Network: true`**.
   Sin esto último, Chrome/CEF bloquea las llamadas de `onlyoffice://` a `localhost`
  y el log muestra varios `OPTIONS` sin ningún `GET`.
- `/v1/models` **filtrado** a los modelos servidos por `/chat/completions`
  (los de `/anthropic` y `/responses` no valen para un cliente OpenAI-compatible).
- `/v1/responses` → 404 inmediato, para que el SDK caiga rápido a `/chat/completions`.
- Reenvía SSE en streaming con `Transfer-Encoding: chunked`.

**Log:** `data/opencode-go-proxy.log` (registra modelo, stream, Origin, cabeceras
del preflight y si la petición trae `Private-Network`).

### `lmstudio-metrics-server.py` (dashboard, 05/09/2026)

**Archivo:** `~/.config/opencode/lmstudio-metrics-server.py`

Servidor web local (puerto 4200) con dashboard de métricas:
- `http://localhost:4200/` → página HTML (última velocidad, media, peticiones, histórico).
- `http://localhost:4200/api/metrics` → JSON crudo de `metrics.json`.

Iniciar:
```bash
python3 ~/.config/opencode/lmstudio-metrics-server.py 4200
```

### Plugin TUI `opencode-sidebar-mimo` (V2, 16/09/2026)

Plugin TUI propio (no npm) **auto-descubierto** en
`~/.config/opencode/plugins/sidebar-mimo/tui.tsx` (formato V2: `Plugin.define({ id, setup })`
importando `@opencode/plugin/tui`). Reproduce la barra lateral de **MiMoCode** en OpenCode:
bloque **Context** (tokens, % usado, límite del modelo, t/s y coste),
**Directorio de trabajo** e **Instrucciones** (AGENTS.md), y la **versión** al final.

En `cli.json` (config TUI de V2) se desactivan los bloques nativos para no duplicar:
`-opencode.sidebar.context` (Context propio) y `-opencode.sidebar.footer` (la ruta ya
aparece en «Directorio de trabajo»).

> ⚠️ En V2 la config TUI es `~/.config/opencode/cli.json`; el antiguo `tui.json` (V1) se
> retiró el 16/09/2026 (archivado en `~/Config/opencode/legacy/`).
> ⚠️ El antiguo plugin npm `opencode-throughput` se **eliminó** el 11/09/2026: su bloque
> «Throughput / Recent» ya no es necesario porque el t/s aparece en el bloque Context.

---

## Timeline completo (`timeline-completo`, 10/08/2026)

El timeline de la TUI de OpenCode (Ctrl+X G) solo muestra las últimas ~6 peticiones (límite hardcodeado; el PR #26861 se cerró sin mergear el 10/10/2026). El script **`~/.local/bin/timeline-completo`** lee el historial completo directamente de `opencode.db` (sqlite3):

```bash
timeline-completo                # Historial completo de la sesión actual
timeline-completo <id_sesión>    # Historial de una sesión concreta
timeline-completo --sesiones     # Lista las sesiones recientes con título
timeline-completo --buscar "txt" # Busca peticiones en TODAS las sesiones
```

Todas las peticiones de Antonio están guardadas en `~/.local/share/opencode/opencode.db` aunque la TUI no las muestre.

---

## Servidores LSP — ❌ retirados en V2 (histórico V1, 10/08/2026)

**V2 no ejecuta servidores LSP** (sin diagnósticos ni herramientas). El bloque `lsp` se **retiró** de `opencode.json` el 16/09/2026 (copia en `~/Config/opencode/legacy/lsp-block-v1.json`). Los binarios siguen instalados y son útiles **por terminal** (`basedpyright`, `tsc --noEmit`, `cargo clippy`, `shellcheck`…). Lo de abajo es **referencia histórica (V1)**.

### Instalados vía npm (`~/.npm-global/bin/`)

| Servidor | Paquete | Para |
|----------|---------|------|
| `typescript-language-server` | `typescript-language-server` | TS/JS |
| `vscode-json-language-server` | `vscode-langservers-extracted` | JSON (y de regalo CSS, HTML, ESLint, Markdown) |
| `yaml-language-server` | `yaml-language-server` | YAML |
| `bash-language-server` | `bash-language-server` | Bash y Zsh (forzado) |
| `marksman` | `pacman -S marksman` (binario autónomo) | Markdown |

### Instalados por otros medios

| Servidor | Cómo | Para |
|----------|------|------|
| `basedpyright-langserver` | `pipx install basedpyright` | Python |
| `clangd` | `pacman -S clang` | C/C++ |
| `rust-analyzer` | `rustup component add rust-analyzer` | Rust |
| `gopls` | `go install golang.org/x/tools/gopls@latest` | Go |

### Herramientas auxiliares

| Herramienta | Cómo | Función |
|-------------|------|---------|
| `shellcheck` | `pacman -S shellcheck` | Linting de scripts bash |
| `shfmt` | `pacman -S shfmt` | Formateo de scripts bash |

> 📌 **Nota zsh:** no existe LSP zsh dedicado (parser tree-sitter-zsh abandonado). Se fuerza `bash-language-server` en `.zsh`/`.zshrc`: navegación y símbolos sí, diagnósticos no.
>
> 📌 **Nota instalación:** el `setup-opencode-completo.sh` (PASO 4b) instala igualmente los binarios de esos servidores; en V2 no se usan como LSP, pero sirven como herramientas de terminal/lint.

---

## Prompts personalizados

### `~/.config/opencode/prompts/`

```
prompts/
└── read-agents.txt    # "Lee AGENTS.md al inicio de cada sesión"
```

⚠️ **Desfasado:** el `opencode.json` actual **no** referencia `prompts/read-agents.txt` ni ningún agente tiene clave `prompt`/`system`; `build` y `plan` leen `AGENTS.md` por autodescubrimiento (desde el 09/12/2026). El fichero se conserva como legado.

### `~/.config/opencode/commands/`

Directorio con **comandos estructurados** para flujos de trabajo:

```
commands/
├── common-ground.md                       # Suposiciones compartidas
├── discovery/
│   ├── create.md                          # Descubrimiento: crear
│   ├── synthesize.md                      # Descubrimiento: sintetizar
│   └── approve.md                         # Descubrimiento: aprobar
├── planning/
│   ├── epic-plan.md                       # Planificación de épica
│   └── impl-plan.md                       # Plan de implementación
├── execution/
│   ├── execute-ticket.md                  # Ejecutar ticket
│   └── complete-ticket.md                 # Completar ticket
└── retrospectives/
    ├── complete-sprint.md                 # Retrospectiva de sprint
    └── complete-epic.md                   # Retrospectiva de épica
```

Estos comandos implementan una **metodología de desarrollo** completa con fases de descubrimiento, planificación, ejecución y retrospectivas.

---

## Estructura de directorios

### `~/.config/opencode/` (activo)

```
.config/opencode/
├── opencode.json              # Config principal (perfil activo)
├── opencode-local.json        # Perfil local
├── opencode-cloud.json        # Perfil cloud
├── cli.json                   # Config TUI V2 (plugin de voz; sidebar-mimo se autodescubre en plugins/)
├── AGENTS.md                  # Instrucciones del sistema
├── .env                       # Variables de entorno
├── package.json               # Vacío ({}): el binario resuelve sus deps
├── package-lock.json          # Lock heredado (no se usa; excluido del backup)
│
├── mcp-fetch-fix.js           # Proxy del MCP fetch (quita la capability resources)
├── init-opencode.sh           # Inicialización completa
├── start-opencode.sh          # Lanzador interactivo
├── start-lmstudio.sh          # Arranque rápido LM Studio (servidor + modelo + proxy)
├── start-lmstudio-server.sh   # Solo servidor LM Studio + proxy (sin cargar modelo)
├── setup-lmstudio-models.sh   # Verificar modelos
├── start-opencode-server.sh    # Lanzador OpenCode/OCV (sin motores por defecto; STRATA=1 / LMSTUDIO=1)
├── sync-opencode.sh           # Sincronización
├── sync-obsidian.sh           # Espejo de los manuales en el vault de Obsidian
├── bootstrap-ocv.sh           # Instalador completo desde limpio
├── check-nvidia-whitelist.sh  # Verificar/actualizar whitelist NVIDIA
├── check-mega-pr.sh           # Vigilar el PR #1174 de MEGAsync (Nautilus 51+)
├── check-setup-completo.sh    # Verificar setup antes de cada backup
├── hardware-query.sh          # Consulta hardware (wrapper)
├── hardware-query.py          # Consulta hardware (motor Python)
├── lmstudio-proxy.py          # Proxy LM Studio + métricas (metrics.json)
├── opencode-go-proxy.py       # Proxy OpenCode Go (4002) + CORS/PNA para OnlyOffice
├── lmstudio-metrics-server.py # Dashboard web de métricas (puerto 4200)
│
├── settings.lmstudio.json     # Settings de LM Studio
│
├── service.json               # 🔐 Password del servicio local V2 (SECRETO: no va a dotfiles ni a informes)
│
├── opencode-voice-modified/   # Plugin de voz
│   ├── index.js               # Punto de entrada (V1)
│   ├── tui.js                 # Puente V2 (Plugin.define)
│   ├── package.json
│   ├── README.md
│   └── lib/
│       ├── stt.js
│       ├── tts.js
│       ├── llm-client.js
│       ├── session.js
│       └── logger.js
│
├── plugins/
│   ├── sidebar-mimo/tui.tsx   # Barra lateral estilo MiMoCode
│   └── nvidia-filter/index.ts # Filtro de modelos NVIDIA (whitelist)
│
├── prompts/
│   └── read-agents.txt
│
├── documentacion/             # Manuales de configuración (22 .md; se espejan en Obsidian)
│
├── commands/
│   ├── common-ground.md
│   ├── discovery/
│   ├── planning/
│   ├── execution/
│   └── retrospectives/
│
├── skills/                   # Skills activas (5 desde 09/12/2026)
│   ├── python-pro/
│   ├── debugging-wizard/
│   ├── cli-developer/
│   ├── prompt-engineer/
│   └── analisis-multimodal/
│
├── skills-disabled/          # Skills desactivadas (64) — recuperables con mv
│
└── data/
    ├── hardware/
    │   ├── index.json        # Información completa del sistema
    │   └── README.txt
    ├── memory/               # Grafo de memoria persistente
    ├── metrics.json          # Métricas de tokens/s del proxy LM Studio
    ├── opencode-go-proxy.log # Log del proxy OpenCode Go (4002)
    ├── onlyoffice-ai/        # Proveedores IA de OnlyOffice (scripts, snapshot, config)
    ├── init.log              # Log de inicialización
    ├── sync.log              # Log de sincronización
    ├── sync-obsidian.log     # Log del espejo a Obsidian
    ├── available_models.txt  # Modelos disponibles
    ├── inxi-summary.txt      # Volcado resumen de `inxi`
    ├── memory_status.txt     # Estado del grafo de memoria
    ├── setup-check.log       # Log de verificación del setup
    ├── nvidia-whitelist.log  # Log del check NVIDIA
    ├── nvidia-whitelist-state.json  # Estado del check NVIDIA
    ├── mega-pr.log           # Log del vigilante del PR #1174 de MEGAsync
    ├── mega-pr-state.json    # Estado del vigilante del PR #1174 de MEGAsync
    ├── rotate-service-password.sh   # 🔐 Rota la password del servicio local V2 (10/10/2026)
    └── rotate-service-password.log  # Log de la rotación (solo hashes, nunca la password)
```

### `~/Config/opencode/` (backup)

Estructura **ordenada** de respaldo (reorganizada el 09/08/2026):

```
Config/opencode/
├── AGENTS.md                  # Copia de respaldo de las reglas
├── backup-opencode.sh         # Script de backup (genera tarball + retención + poda)
├── sync-opencode.sh           # Copia de respaldo del sincronizador
├── bootstrap-ocv.sh           # Instalador de voz desde limpio
├── setup-opencode-completo.sh # 🔗 ENLACE SIMBÓLICO → sesion-opencode/ (instalador completo, sin duplicar)
│
├── backups/                   # 🎯 CARPETA DE BACKUPS
│   ├── opencode/              # Tarballs opencode-backup-*.tar.gz (1/día, 30 días)
│   └── mcp-memory-backup-*.jsonl  # Backups del grafo de memoria (1/día, 30 días)
│
├── data/
│   ├── onlyoffice-ai/         # Integración IA de OnlyOffice (script + snapshot + doc)
│   ├── dropbox/               # Config oficial + CLI de Dropbox
│   ├── memory/                # Grafo de memoria (copia estable → dotfiles)
│   └── ...                    # Logs y estado
│
├── documentacion/             # 📚 Manuales en Markdown (01-09 + README + hardware-info, etc.)
├── sesion-opencode/           # Setup completo + scripts/config sincronizados cada 30 min
│   ├── setup-opencode-completo.sh   # Instalador completo (con PASO 19: OnlyOffice)
│   ├── backup-opencode.sh
│   └── ...                    # Resto de scripts/config sincronizados (sin manuales)
│
├── legacy/                    # Obsoletos (tui.json V1, lsp-block-v1.json, logs retirados)
└── (respaldo-config/ fue eliminado el 09/08/2026 por obsoleto)
```

> 🔐 **`service.json`** guarda la **contraseña del servicio local V2** de OpenCode (la copia viva es
> `~/.local/state/opencode/service.json`). Es un **secreto**: nunca a `~/Documentos/dotfiles/` ni a
> informes. ⚠️ Ojo: el **escáner de claves del backup no lo detecta**, porque su patrón busca formas
> de API key y no una contraseña suelta. Desde el **10/10/2026** el `sync` **no lo propaga** a
> `~/Config/opencode/` (el `backup-opencode.sh` además lo excluye del volcado a dotfiles y el
> `.gitignore` del repo incluye `**/service.json`), así que no llega al repo.

> 🗑️ **Restos del experimento de modelo local — ELIMINADOS (11/10/2026)**: `models/Qwen3.5-9B-Q6_K.gguf`
> (**7,45 GB**, duplicado del que sirve LM Studio desde `~/.lmstudio/models/Qwen/`) y
> `qwen-qwen3.5-9b.json`. El 10/10/2026 se decidió conservarlos; el **11/10/2026** Antonio autorizó
> su borrado para liberar espacio (los Qwen siguen disponibles en LM Studio y en `~/modelos_ia`).

### 🔄 Rotación de la contraseña del servicio V2 (10/10/2026)

El servicio local V2 se autentica con la password de `service.json`. Si se filtra (se pegó en un
chat, en un informe o en el historial), se rota con:

```bash
bash ~/.config/opencode/data/rotate-service-password.sh
```

- Está pensado para lanzarse **desacoplado** (`setsid`; lo hace el agente): `opencode service set
  password …` **detiene el servicio**, así que el script arranca con un `sleep 8` de margen para que
  el turno en curso termine de responder antes de tumbarlo.
- Genera una password nueva de **43 caracteres** (`openssl rand -base64 64` filtrado a
  alfanuméricos), la aplica (`service set password` + `service start`), consulta `service status` y
  `/api/info`, y **verifica el cambio** comparando el hash de antes con el de después.
- El log (`data/rotate-service-password.log`) guarda **solo hashes sha256 truncados**: nunca la
  password en claro.
- Tras rotarla, `sync-opencode.sh` mantiene `service.json` fuera de `~/Config/opencode/` y
  `backup-opencode.sh` lo excluye del volcado a dotfiles (ver la tabla de claves de abajo).

### Política de retención de backups

| Regla | Detalle |
|-------|---------|
| **Retención** | Tarballs y copias del grafo con más de 30 días (`LOG_RETENTION_DAYS`) se borran automáticamente |
| **Poda diaria** | Solo se conserva el **último** tarball y la **última copia del grafo** de cada día (`sort | tail -1`). Desde el 10/10/2026 el sync regenera el backup cada 30 min, así que sin poda se acumularían decenas al día |
| **Total esperado** | ~30 tarballs (~50 MB) + ~30 copias del grafo (~8 MB) en estado estable |
| **Logs excluidos** | El tarball **no** incluye `data/*.log` (logs de ejecución volátiles); la copia de dotfiles tampoco (rev. 11/10/2026) |
| **Carpetas** | Tarballs: `~/Config/opencode/backups/opencode/` · Copias del grafo: `~/Config/opencode/backups/mcp-memory-backup-*.jsonl` |

### 🔐 Claves de API y copia en dotfiles (rev. 10/10/2026)

| Regla | Detalle |
|-------|---------|
| **Dónde SÍ van las claves** | En `~/Config/opencode/`: dentro de los tarballs (`credenciales/auth.json`) y **embebidas en el instalador** |
| **Dónde NUNCA** | En `~/Documentos/dotfiles/` |
| **Permisos** | El tarball se crea con `umask 077` + `chmod 600`; su directorio, con `chmod 700`. Antes quedaban en `644`/`755` (legibles por cualquier usuario) |
| **Volcado a dotfiles** | `rsync -a --delete --delete-excluded` — el segundo flag es **imprescindible**: con solo `--delete`, lo que está excluido **no se purga** del destino |
| **Grafo de memoria** | **No se excluye** de dotfiles, pero va en **UNA sola copia** (`data/memory/memory.jsonl`). Las copias fechadas `mcp-memory-backup-*.jsonl` se quedan solo en local (eran **179** versionadas) |
| **`backups/` excluido** | Se excluye **todo** el directorio `backups/` del volcado (tarballs y copias fechadas del grafo se quedan solo en local). Desde el 22/09/2026; antes solo se excluía `backups/opencode/` y se colaban restos como `.lmstudio/` |
| **Saneado del instalador** | En dotfiles sale con las claves como `TU_CLAVE_AQUI`. **Nunca** sanear el canónico de `sesion-opencode/` |
| **`service.json`** | 🔐 Guarda la **password del servicio local V2** de OpenCode (copia viva en `~/.local/state/opencode/service.json`). Fuera de dotfiles y fuera de informes. ⚠️ El `git grep` de abajo **no lo detecta**: su patrón no cubre contraseñas sueltas |

Verificar antes de commitear:

```bash
cd ~/Documentos/dotfiles
git grep -nIP '(nvapi-|oc_sk_)[A-Za-z0-9_-]{15,}|(^|[^A-Za-z0-9])sk-[A-Za-z0-9]{25,}|AEMET_API_KEY=[A-Za-z0-9]{15,}' -- ':(exclude)*.md'
```
