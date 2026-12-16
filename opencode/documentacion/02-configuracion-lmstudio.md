# 🖥️ Configuración de LM Studio + Proxy

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Activo · 9B bajo petición (el perfil local usa Strata) | 26/07/2026 · rev. 16/11/2026 | Antonio |

> Servidor de inferencia principal con proxy en puerto 4001

---

## 📑 Índice


1. [Descripción general](#descripción-general)
2. [Proxy de LM Studio (`lmstudio-proxy.py`)](#proxy-de-lm-studio)
3. [Script de inicialización (`init-opencode.sh`)](#script-de-inicialización)
4. [Script de arranque rápido (`start-lmstudio.sh`)](#script-de-arranque-rápido)
5. [Lanzador de OpenCode (`start-opencode-server.sh`)](#lanzador-de-opencode)
6. [Settings de LM Studio](#settings-de-lm-studio)
7. [Variables de entorno](#variables-de-entorno)
8. [Servicios systemd](#servicios-systemd)
9. [Flujo completo de arranque](#flujo-completo-de-arranque)
10. [Modelo activo](#modelo-activo)

---

## Descripción general

**LM Studio** es el **motor bajo petición** para el modelo `qwen3.8-9b` (80K de contexto), que se pide con `LMSTUDIO=1 ocv` o `start-lmstudio.sh`. Ya no es el motor del perfil local: desde el 16/11/2026 `ocv-local`/`opencode-local` usan **Strata** (`:8090`). Se ejecuta en el puerto `1234` y se accede a través del proxy `4001`.

### Arquitectura

```
OpenCode → http://localhost:4001/v1 (proxy) → http://localhost:1234/v1 (LM Studio)
```

- **Puerto LM Studio (1234):** API directa del servidor
- **Puerto Proxy (4001):** Proxy Python de reenvío con métricas (tokens/s) y workaround de Qwen 3.8
- **Provider en OpenCode (V2):** `local/qwen3.8-9b` (id de provider `local`) con baseURL `http://localhost:4001/v1`. En V1 era `lmstudio/qwen3.8-9b`, pero en V2 el id `lmstudio` choca con el provider builtin y no resuelve; por eso se usa un provider propio `local` con el paquete nativo `@opencode/ai/providers/openai-compatible`.

---

## Proxy de LM Studio

### Archivo: `~/.config/opencode/lmstudio-proxy.py`

### ¿Qué hace?

Proxy HTTP **de reenvío** entre OpenCode y LM Studio. **No** carga ni descarga modelos
(eso lo hace `start-lmstudio.sh` al arrancar OpenCode, ver más abajo):

1. Recibe las peticiones de OpenCode en el puerto `4001` y las reenvía a `http://localhost:1234`
2. Registra **métricas por petición** (modelo, tokens, tiempo, tok/s) en `data/metrics.json`
   (`ENABLE_METRICS=true` + `METRICS_EXPORT_PATH` del `.env`); conserva las últimas 500
3. Inyecta `stats.tokens_per_second` en las respuestas **no-streaming** (barra lateral de la TUI)
4. Con streaming (SSE) estima los tokens del buffer (`chars / 4` si LM Studio no reporta `usage`)
5. Aplica un **workaround para Qwen 3.8**: si falta un mensaje con `role: 'user'`, añade uno `'(cont.)'`
6. Quita el prefijo `lmstudio/` del nombre de modelo si llegara con él
7. Usa un **timeout de 300 s** para generaciones largas (no 600)

> ⚠️ El proxy **no** gestiona carga/descarga de modelos ni devuelve `503`.

### Código (extracto real)

```python
LM   = "http://localhost:1234"   # LM Studio API
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 4001
METRICS_LOCK = threading.Lock()
MAX_RECORDS  = 500

# Reenvío con timeout de 300 s
r = urllib.request.urlopen(urllib.request.Request(
    f"{LM}{self.path}", data=json.dumps(body).encode(),
    headers={"Content-Type": "application/json"}), timeout=300)

# Workaround Qwen 3.8 (solo si falta un mensaje de usuario)
if not any(m.get('role') == 'user' for m in body.get('messages', [])):
    body['messages'].append({'role': 'user', 'content': '(cont.)'})
```

---

## Script de inicialización

### Archivo: `~/.config/opencode/init-opencode.sh`

Script **completo** de inicialización y verificación (al iniciar sesión vía systemd). Realiza 5 pasos:

> ⚠️ **Estado actual (rev. 25/10/2026): el servicio `init-opencode.service` sigue DESHABILITADO.**
> Desde el 25/10/2026 solo arranca sola (con `Linger=yes`, sin login gráfico) la unidad
> `opencode-serve` (servidor de OpenCode). **LM Studio NO arranca por defecto**: ni al
> encender, ni al abrir `opencode`/`ocv`, ni por el proxy. Se levanta solo cuando Antonio
> lo pide: `LMSTUDIO=1 ocv` o `bash ~/.config/opencode/start-lmstudio.sh`
> (idempotente). `init-opencode.sh` se usa como comprobación manual
> (`bash ~/.config/opencode/init-opencode.sh`).
> 📖 Detalle de las unidades: `13-acceso-movil-servicios.md`.

### Paso 1: Servidor LM Studio

```bash
if curl -s -o /dev/null http://127.0.0.1:1234/v1/models; then
    log "✅ Servidor LM Studio ya está corriendo"
else
    $LMSTUDIO_BIN server start  # lms server start
fi
```

### Paso 2: Cargar modelo con 80K contexto

```bash
$LMSTUDIO_BIN load "qwen3.8-9b" -c 81920 -y
```

Verifica que el contexto aplicado sea `81920`. Si no, reintenta.
Usa `lms ps` para comprobar el contexto actual.

### Paso 3: Iniciar proxy (puerto 4001)

```bash
nohup python3 "$SCRIPT_DIR/lmstudio-proxy.py" 4001 > /tmp/lmstudio-proxy.log 2>&1 &
```

### Paso 4: Fijar contexto en settings.json

Modifica `~/.lmstudio/settings.json` para que `defaultContextLength` sea `81920`:

```json
{
  "defaultContextLength": {"type": "custom", "value": "81920"}
}
```

### Paso 5: Verificaciones

- Lista modelos disponibles (guarda en `data/available_models.txt`)
- Comprueba persistencia del grafo de memoria
- Verifica index de hardware
- Comprueba archivo `.env`

### Log de inicialización

Todo se registra en: `~/.config/opencode/data/init.log`

---

## Script de arranque rápido

### Archivo: `~/.config/opencode/start-lmstudio.sh`

Versión simplificada para ejecución manual:

```bash
# 1. Arrancar servidor si no responde en 1234
curl -s http://localhost:1234/v1/models >/dev/null || $LMSTUDIO_BIN server start

# 2. Si el modelo YA está cargado (lms ps), se OMITE la recarga
if ! $LMSTUDIO_BIN ps | grep -q "qwen3.8-9b"; then
    $LMSTUDIO_BIN unload --all
    $LMSTUDIO_BIN load "qwen3.8-9b" -c 81920 -y
fi

# 3. Proxy gestionado por systemd (desde el 25/10/2026)
systemctl --user start lmstudio-proxy.service   # si ya está activo, no se toca
# El script real NO mata el proxy de systemd; solo usa el modo antiguo
# (pkill + setsid python3 lmstudio-proxy.py 4001) si la unidad no existe.
```

> 💡 Si el modelo ya está en VRAM, `start-lmstudio.sh` **omite** `unload`/`load` para no
> recargar ni abrir la GUI de LM Studio innecesariamente (verificado con `lms ps`).

---

## Lanzador de OpenCode

### Archivo: `~/.config/opencode/start-opencode-server.sh`

Script **lanzador real** que ejecuta `opencode`/`ocv` (el binario `~/.local/bin/opencode` es un enlace simbólico a este script). Rev. **07/11/2026**:

1. **LM Studio:** **nunca por defecto**. Solo se toca con `LMSTUDIO=1` → carga servidor + modelo
   9B + proxy. El perfil local (`ocv-local`/`opencode-local`) ya **no** lo pide: usa **Strata**.
   En el perfil cloud (`SKIP_LMSTUDIO=1`) no se toca nada.
2. **Strata** (motor local): **solo se arranca si se pide con `STRATA=1`** (política del
   16/11/2026). Sin esa variable el lanzador no toca Strata. Con ella, `asegurar_strata` pide
   `http://127.0.0.1:8090/v1/models`; si no responde, `lms unload --all` (si había modelos
   cargados) + `systemctl --user start strata` y espera hasta 90 s al puerto.
3. Ejecuta `exec "${REAL_OPENCODE}" "$@"` (binario real en `/usr/bin/opencode`).

| Variable | Efecto |
|----------|--------|
| `LMSTUDIO=1` | Arranca LM Studio bajo petición (servidor + 9B + proxy); **desactiva Strata** |
| `SKIP_LMSTUDIO=1` | No toca LM Studio ni carga modelo local (perfil cloud) |
| `SKIP_STRATA=1` | No arranca Strata (el perfil local ya no lo usa: lleva `STRATA=1`) |
| `STRATA=1` | Arranca Strata bajo petición (sin él no se toca) |
| `STRATA_FORZAR=1` | Alias de `STRATA=1` (compatibilidad) |

> ⚠️ **Nota:** existe también `start-opencode.sh` (antiguo): verifica el puerto 1234 y **arranca `lms server start` si no responde** (no carga modelo ni proxy). El **lanzador real** que se usa es `start-opencode-server.sh` (el symlink `~/.local/bin/opencode` apunta a este), que no toca LM Studio por defecto.

### Vigilante del servidor: `lm-studio-watchdog.timer`

`~/.local/bin/lm-studio-watchdog` comprueba **cada 5 min** que el servidor `:1234` responde
(anti «servidor mudo»), con `OnBootSec=3min` y `Nice=10` (~14 ms de CPU por pasada). Está
**deshabilitado** (`disabled`) desde el 25/10/2026: sin LM Studio permanente no hay nada que
vigilar. Se puede arrancar a mano junto con LM Studio. Pertenece al entorno de Hermes, pero
afecta directamente al agente `local` de OpenCode.

---

## Settings de LM Studio

### Archivo: `~/.config/opencode/settings.lmstudio.json`

Copia de respaldo de la configuración de la GUI de LM Studio. El archivo **vivo** que lee
el servidor es `~/.lmstudio/settings.json` (ahí es donde se fija el contexto). Contenido
real del respaldo:

| Parámetro | Valor |
|-----------|-------|
| `language` | `es` (español) |
| `downloadsFolder` | `/home/antonio/.lmstudio/models` |
| `developerMode` | `true` (habilitado) |
| `autoLoadBundledLLM` | `true` |
| `modelLoadingGuardrails.mode` | `high` |
| `chat` / `developer` / `ui` / `sidebar` | Preferencias de la interfaz (chat, actualizaciones, barra lateral…) |

El **contexto de 80K** no vive en este respaldo, sino en `~/.lmstudio/settings.json` del
servidor, donde `defaultContextLength` es `{"type":"custom","value":"81920"}` (lo fija el
PASO 2 de `init-opencode.sh`, verificado el 10/10/2026). Esa ventana permite que el modelo
maneje conversaciones largas y archivos grandes sin perder el hilo.

---

## Variables de entorno

Del archivo `.env`:

```bash
# No hay variables específicas de LM Studio en .env
# El proxy se configura directamente en opencode.json:
# "options": {"baseURL": "http://localhost:4001/v1"}
```

El provider en `opencode.json` (sintaxis V2, provider propio `local`):

```json
"providers": {
  "local": {
    "name": "LM Studio (Qwen 3.8)",
    "package": "@opencode/ai/providers/openai-compatible",
    "settings": {
      "baseURL": "http://localhost:4001/v1",
      "apiKey": "lm-studio"
    },
    "models": {
      "qwen3.8-9b": {
        "name": "Qwen 3.8 - Tool Calling Excellence",
        "capabilities": { "tools": true, "input": ["text"], "output": ["text"] },
        "limit": { "context": 81920, "output": 8192 }
      }
    }
  }
}
```

> 📌 En V1 el provider se llamaba `lmstudio` y usaba `@ai-sdk/openai-compatible`. En V2 el id
> `lmstudio` choca con el provider builtin y no resuelve, por eso se usa el provider propio
> `local` con el paquete nativo `@opencode/ai/providers/openai-compatible`.

---

## Servicios systemd

### Servicio de inicialización (systemd user)

**Archivo:** `~/.config/systemd/user/init-opencode.service`

```ini
[Unit]
Description=OpenCode - arranca LM Studio, modelo 80K y proxy
After=network.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/home/antonio/.config/opencode/init-opencode.sh
StandardOutput=append:/home/antonio/.config/opencode/data/init.log
StandardError=append:/home/antonio/.config/opencode/data/init.log

[Install]
WantedBy=default.target
```

Se activa con:
```bash
systemctl --user enable init-opencode.service
systemctl --user start init-opencode.service
```

> ⚠️ **Actualmente está DESHABILITADO** (`systemctl --user is-enabled` → `disabled`):
> la carga de LM Studio al arranque ya no existe. **LM Studio solo se levanta bajo
> petición** (`LMSTUDIO=1 ocv` o `start-lmstudio.sh`; `ocv-local` usa Strata); las unidades
> `lmstudio-proxy` y `qwen-model-load` están deshabilitadas a propósito.

---

## Flujo completo de arranque

```
1. Abrir opencode / ocv   →  ningún motor local por defecto
   ↓
2. start-opencode-server.sh (lanzador real)
   ↓
3. LM Studio NO se toca (por defecto)
   ↓
4. Strata: NO se toca salvo `STRATA=1` (ocv-local lo exporta); entonces
   systemctl --user start strata → http://127.0.0.1:8090/v1
   ↓
5. exec /usr/bin/opencode (con la config del perfil elegido)
```

Rama bajo petición (`LMSTUDIO=1 ocv`; `ocv-local` ya usa Strata, no LM Studio):

```
1. start-lmstudio.sh
   ├── 1.0. si Strata responde en :8090 → systemctl --user stop strata
   ├── 1.1. lms server start (puerto 1234)
   ├── 1.2. lms unload + lms load qwen3.8-9b -c 81920
   └── 1.3. lmstudio-proxy.service (puerto 4001)
   ↓
2. exec /usr/bin/opencode
   ↓
3. OpenCode → http://localhost:4001/v1 → Proxy → http://localhost:1234/v1 → Modelo
```

> El servicio systemd `init-opencode.service` (arranque al iniciar sesión) sigue
> **DESHABILITADO**. Al encender el equipo (`Linger=yes`) arrancan `opencode-serve` y
> `opencode-go-proxy`, nunca LM Studio.
> **LM Studio no arranca nunca por defecto**: es una decisión de Antonio del 25/10/2026.
> 📖 `13-acceso-movil-servicios.md`.

---

## Modelo activo

| Propiedad | Valor |
|-----------|-------|
| **Modelo** | `qwen3.8-9b` (Qwen 3.8 - 9B parámetros) |
| **Contexto** | 81.920 tokens |
| **Output máximo** | 8.192 tokens |
| **Tool calling** | ✅ Sí |
| **Provider SDK** | `@opencode/ai/providers/openai-compatible` (nativo V2; provider `local`) |
| **Servidor** | LM Studio (puerto 1234) |
| **Proxy** | Python (puerto 4001) |

### 📦 Repos de los modelos (Hugging Face)

Los modelos son **GGUF en cuantización Q6_K** (~7,5 GB) y se descargan de Hugging Face:

| En LM Studio | Repo de Hugging Face |
|--------------|----------------------|
| `qwen3.8-9b` (principal) | `empero-ai/Qwen3.8-9B-Distill-GGUF` |
| `qwen3.5-9b` | `unsloth/Qwen3.5-9B-GGUF` |
| `gemma-4-e4b` | `lmstudio-community/gemma-4-E4B-it-GGUF` |

```bash
lms get empero-ai/Qwen3.8-9B-Distill-GGUF@Q6_K --yes
lms get unsloth/Qwen3.5-9B-GGUF@Q6_K --yes
```

> ⚠️ **Corregido el 22/09/2026:** el PASO 3 de `setup-opencode-completo.sh` usaba
> `lms library list` y `lms download` — comandos que **no existen** (los correctos son
> `lms ls` y `lms get`) — y el repo `qwen/qwen3.8-9b`, que tampoco es válido. Nunca habría
> detectado ni descargado los modelos. Ahora usa el bucle correcto con estos 3 repos.
>
> ⚠️ El repo `empero-ai/Qwen3.8-9B-Distill` (sin `-GGUF`) solo tiene **safetensors**, que
> LM Studio no usa.

---

## Comandos útiles

```bash
# Ver estado de LM Studio
lms status

# Ver procesos cargados
lms ps

# Cargar modelo manualmente
lms load qwen3.8-9b -c 81920 -y

# Descargar modelo
lms unload qwen3.8-9b

# Iniciar/parar servidor
lms server start
lms server stop

# Ver logs del proxy
tail -f /tmp/lmstudio-proxy.log

# Probar conexión
curl http://localhost:1234/v1/models
curl http://localhost:4001/v1/models

# Inicialización completa manual
bash ~/.config/opencode/init-opencode.sh

# Arranque rápido
bash ~/.config/opencode/start-lmstudio.sh
```
