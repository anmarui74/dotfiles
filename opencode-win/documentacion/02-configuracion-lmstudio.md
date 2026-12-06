# 🖥️ Configuración de LM Studio + Proxy (Windows)

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Proveedor principal local | 10/09/2026 · rev. 22/11/2026 | Antonio |

> Servidor de inferencia local con proxy en puerto 4001 · equivalente Windows del setup Linux

> ⚠️ **OpenCode V2 2.4.5**: configuración CLI via cli.json (copiado a cada directorio de perfil), `tui.json` obsoleto.

---

## 📓 Índice

1. [Descripción general](#descripción-general)
2. [Proxy de LM Studio (`lmstudio-proxy.py`)](#proxy-de-lm-studio)
3. [Script de arranque (`start-lmstudio.ps1`)](#script-de-arranque)
4. [Lanzador de OpenCode (`ocv`)](#lanzador-de-opencode)
5. [Settings de LM Studio](#settings-de-lm-studio)
6. [Variables de entorno](#variables-de-entorno)
7. [Servicios y tareas programadas](#servicios-y-tareas-programadas)
8. [Flujo completo de arranque](#flujo-completo-de-arranque)
9. [Modelo activo](#modelo-activo)
10. [Comandos útiles](#comandos-útiles)

---

## Descripción general

**LM Studio** es el servidor de inferencia **local** de la configuración de OpenCode en Windows. Proporciona el modelo `qwen3.8-9b` (Qwen 3.8, 9B, Q6_K) con 80K de contexto. Se ejecuta como servidor local en el puerto `1234` y se accede a través de un proxy Python en el puerto `4001`.

### Arquitectura

```
OpenCode → http://localhost:4001/v1 (proxy) → http://localhost:1234/v1 (LM Studio)
```

- **Puerto LM Studio (1234):** API directa del servidor
- **Puerto Proxy (4001):** `lmstudio-proxy.py` — reenvía peticiones y mide tokens/s
- **Provider en OpenCode:** `local/qwen3.8-9b` (provider propio `local`, baseURL `http://localhost:4001/v1`)

El modelo es de **razonamiento** ("thinking"): genera `reasoning_content` antes del contenido final. El tool calling funciona nativamente.

---

## Proxy de LM Studio

### Archivo: `C:\Users\anmarui74\.config\opencode\lmstudio-proxy.py`

### ¿Qué hace?

Proxy HTTP entre OpenCode y LM Studio con **métricas de rendimiento**:

1. Recibe peticiones de OpenCode en el puerto `4001`
2. Las reenvía a LM Studio (`127.0.0.1:1234`)
3. Para respuestas **no streaming**, inyecta `stats.tokens_per_second` (y prompt/completion tokens, latencia)
4. Para respuestas **streaming**, mide TTFT y tokens/s (con `usage` del último chunk si viene)
5. Guarda un histórico en `C:\Users\anmarui74\.config\opencode\data\metrics.json` (últimas 500 peticiones + media de tokens/s)

### Características técnicas

| Aspecto | Detalle |
|---------|---------|
| Lenguaje | Python 3.14 (solo **stdlib**: `http.server`, `urllib`) |
| Sin dependencias | ✅ No necesita `pip install` |
| Endpoint de salud | `GET http://127.0.0.1:4001/health` |
| Timeout upstream | 600 s (generaciones largas) |
| Variable de entorno | `PROXY_PORT`, `LMSTUDIO_UPSTREAM`, `METRICS_EXPORT_PATH`, `ENABLE_METRICS` |

> ⚠️ **Diferencia con Linux:** el proxy de Linux hacía *cambio automático de modelo* (descarga/carga vía `lms`). En Windows el proxy **no** hace eso: la carga del modelo la gestiona `start-lmstudio.ps1`, que es más robusto.

---

## Script de arranque

### Archivo: `C:\Users\anmarui74\.config\opencode\start-lmstudio.ps1`

Equivalente Windows de `start-lmstudio.sh` / `init-opencode.sh`. Es **portable** (autodetecta `lms.exe` y `python.exe`) e **idempotente** (no reinicia lo que ya está):

| Paso | Qué hace |
|------|----------|
| 1 | `lms server start` si el servidor no responde en el puerto 1234 |
| 2 | `lms load qwen3.8-9b --gpu max -c 80000 -y` si el modelo no está en VRAM |
| 3 | Arranca `lmstudio-proxy.py` (oculto) si el puerto 4001 no responde |

```powershell
# Uso manual
powershell -ExecutionPolicy Bypass -File "C:\Users\anmarui74\.config\opencode\start-lmstudio.ps1"

# Con parámetros
powershell -ExecutionPolicy Bypass -File "C:\Users\anmarui74\.config\opencode\start-lmstudio.ps1" `
  -Model "qwen3.8-9b" -ContextLength 80000 -ProxyPort 4001
```

---

## Lanzador de OpenCode

En Windows no hay scripts `.sh` ni symlinks: los lanzadores son **funciones del perfil de PowerShell** (`C:\Users\anmarui74\OneDrive\Documentos\WindowsPowerShell\Microsoft.PowerShell_profile.ps1`).

| Comando | Qué hace |
|---------|----------|
| `ocv` | Ejecuta `start-lmstudio.ps1` + servidor TTS y abre OpenCode con el directorio global (`~\.config\opencode`, perfil base) |
| `ocv-local` | Igual, pero con el perfil `local` (`opencode-local.json` → `~\.config\opencode-profiles\local`, agente `local`, MCP `memory`) |
| `ocv-cloud` | Abre OpenCode con el perfil `cloud` (`opencode-cloud.json` → `~\.config\opencode-profiles\cloud`, agente `cloud`, providers locales bloqueados, sin LM Studio) |
| `ocv-status` | Muestra estado del servidor (1234), modelo en VRAM, proxy (4001) y servidor TTS (4210) |
| `tts-server` | Gestiona el servidor TTS persistente (`status`/`start`/`stop`/`restart`) |

Con OpenCode **V2** el perfil se selecciona con **`OPENCODE_CONFIG_DIR`** (directorio que contiene `opencode.jsonc`) y hay que lanzar el CLI con **`--standalone`** para que use un servidor privado; la variable `OPENCODE_CONFIG` ya **no** se tiene en cuenta. Las funciones guardan y restauran `OPENCODE_CONFIG_DIR` al salir, para no dejar la sesión "pegada" a un perfil.

> ⚠️ **No aplica en Windows:** `start-opencode-server.sh`, `start-opencode.sh` y el

> symlink `~/.local/bin/opencode` no existen. El `opencode` real se instala global por

> npm (`@opencode/cli`, V2).

---

## Settings de LM Studio

En Windows no se modifica `~/.lmstudio/settings.json` desde el instalador. El contexto se fija **explícitamente** en la carga:

```powershell
lms load qwen3.8-9b --gpu max -c 80000 -y
```

| Parámetro | Valor |
|-----------|-------|
| Contexto cargado | 80.000 tokens (`lms ps` muestra `80128`) |
| GPU | `--gpu max` (RTX 4070 Ti SUPER, 16 GB VRAM) |
| Modelo en disco | `C:\Users\anmarui74\.lmstudio\models\Qwen\Qwen3.8-9B\Qwen3.8-9B-Q6_K.gguf` |

---

## Variables de entorno

El proxy y el modelo se configuran en el bloque `providers.local` de `opencode.jsonc` (los perfiles local y cloud lo heredan). La API key se toma de `LMSTUDIO_API_KEY` (el proxy no la exige: usa `apiKey: "lm-studio"`):

```json
"local": {
  "name": "LM Studio (Qwen 3.8)",
  "env": [ "LMSTUDIO_API_KEY" ],
  "package": "@opencode/ai/providers/openai-compatible",
  "settings": { "baseURL": "http://localhost:4001/v1", "apiKey": "lm-studio" },
  "models": {
    "qwen3.8-9b": {
      "name": "Qwen 3.8 - Tool Calling Excellence",
      "capabilities": { "tools": true, "input": ["text"], "output": ["text"] },
      "limit": { "context": 80000, "output": 8192 }
    }
  }
}
```

> 💡 En V2 el id `lmstudio` no resuelve (choca con el builtin); por eso el provider propio se llama `local`.

---

## Servicios y tareas programadas

> ⚠️ **No aplica en Windows (systemd):** los servicios `init-opencode.service` y los

> timers de Linux no existen. La carga de LM Studio + modelo + proxy ocurre **al

> ejecutar `ocv`** (función del perfil), no al iniciar sesión.

Si se quiere automatizar (backup diario, verificación NVIDIA), el instalador soporta la creación de tareas en el **Programador de tareas** de Windows:

```powershell
# Durante la instalación
powershell -ExecutionPolicy Bypass -File "D:\Linux\Config\opencode-win\instalar-opencode-win.ps1" -WithTasks
```

---

## Flujo completo de arranque

```
1. Abrir una ventana NUEVA de PowerShell y escribir: ocv
   ↓
2. Función ocv del perfil:
   ├── 2.1. start-lmstudio.ps1
   │        ├── lms server start (puerto 1234)
   │        ├── lms load qwen3.8-9b --gpu max -c 80000
   │        └── lmstudio-proxy.py (puerto 4001, oculto)
   └── 2.2. perfil base: directorio global (~\.config\opencode)
   ↓
3. opencode (perfil global/base, agente por defecto 'cloud')
   ↓
4. OpenCode → http://localhost:4001/v1 → Proxy → http://localhost:1234/v1 → Modelo
```

---

## Modelo activo

| Propiedad | Valor |
|-----------|-------|
| **Modelo** | `qwen3.8-9b` (Qwen 3.8 - 9B parámetros, Q6_K, 7,04 GB) |
| **Contexto** | 80.000 tokens cargados (`lms load -c 80000`; límite declarado en el provider: 80.000, corregido el 02/12/2026 para que coincida con LM Studio) |
| **Output máximo** | 8.192 tokens (config) |
| **Razonamiento** | ✅ Sí (`reasoning_content`) |
| **Tool calling** | ✅ Sí |
| **Provider SDK** | `@opencode/ai/providers/openai-compatible` |
| **Servidor** | LM Studio (puerto 1234) |
| **Proxy** | Python (puerto 4001) |
| **Velocidad medida** | ~100-120 tok/s en RTX 4070 Ti SUPER |

---

## Comandos útiles

```powershell
# Ver estado de LM Studio (CLI en C:\Users\anmarui74\.lmstudio\bin\lms.exe)
lms server status
lms ps

# Cargar / descargar el modelo manualmente
lms load qwen3.8-9b --gpu max -c 80000 -y
lms unload qwen3.8-9b

# Iniciar / parar servidor
lms server start
lms server stop

# Probar conexión
Invoke-RestMethod -Uri "http://127.0.0.1:1234/v1/models"
Invoke-RestMethod -Uri "http://127.0.0.1:4001/v1/models"
Invoke-RestMethod -Uri "http://127.0.0.1:4001/health"

# Ver métricas del proxy
Get-Content "C:\Users\anmarui74\.config\opencode\data\metrics.json" | ConvertFrom-Json

# Arranque completo
ocv
ocv-status

# Liberar VRAM
lms unload --all
```

---

> 📁 `C:\Users\anmarui74\.config\opencode\lmstudio-proxy.py` · `start-lmstudio.ps1` · `opencode-local.json`

> 📁 Backup: `D:\Linux\Config\opencode-win\config\`
