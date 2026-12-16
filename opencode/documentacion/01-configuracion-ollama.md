# 🦙 Configuración de Ollama + Proxy
Referencia histórica del antiguo proveedor Ollama + LiteLLM — **EN DESUSO**.

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ⚠️ **EN DESUSO** (retirado, se usa LM Studio) | 26/07/2026 · rev. 01/12/2026 | Antonio |

> ⚠️ **EN DESUSO.** Antonio migró de Ollama a **LM Studio** (ver `02-configuracion-lmstudio.md`).
> Este manual se conserva solo como referencia histórica: no describe la configuración activa.
> Los ficheros que describe (`ollama-proxy.py` y `litellm-config.yaml`) **ya no existen** en
> `~/.config/opencode/`; se eliminaron al retirar el provider. El puerto 11434 y los modelos `llama3.1`, `gemma4`, `deepseek-r1` y `qwen3.5` **ya no se usan desde OpenCode** (ahora el modelo por defecto es `opencode-go/deepseek-v4.1-flash` en la nube y Strata en `:8090` en local). ⚠️ Ollama **sigue instalado** pero su servicio (`ollama.service`) está **parado y deshabilitado** desde el **11/10/2026**, así que el puerto 11434 ya no escucha; en `~/.ollama/` solo quedan config/caché/claves, **no hay modelos descargados** (16/12/2026).

---

## 📑 Índice


1. [Descripción general](#descripción-general)
2. [Proxy de Ollama (`ollama-proxy.py`)](#proxy-de-ollama)
3. [Configuración LiteLLM](#configuración-litellm)
4. [Variables de entorno](#variables-de-entorno)
5. [Modelos disponibles](#modelos-disponibles)
6. [Flujo de funcionamiento](#flujo-de-funcionamiento)
7. [Problemas conocidos y workarounds](#problemas-conocidos)

---

## Descripción general

Ollama es el **servidor de inferencia local** que se usó inicialmente antes de migrar a LM Studio. Actualmente **no está activo como provider** en OpenCode y su servicio está **parado y deshabilitado** (11/10/2026); **ya no quedan modelos descargados** en disco (comprobado el 16/12/2026), así que para usarlo habría que arrancar Ollama y volver a descargarlos.

El proxy de Ollama (`ollama-proxy.py`) estaba diseñado para **sortear el bug #34892** del SDK `@ai-sdk/openai-compatible`, que serializa `function.name` como `undefined` en las tool calls.

---

## Proxy de Ollama

### Archivo: `~/.config/opencode/ollama-proxy.py` (archivado/eliminado)

> ⚠️ Este archivo **ya no existe** en `~/Config/opencode/` (se eliminó en la limpieza del 09/08/2026). Se documenta aquí solo como referencia histórica del bug #34892.

### ¿Qué hace?

1. **Proxy HTTP** que se sitúa entre OpenCode y Ollama
2. Parchea el **bug #34892** de serialización de tools
3. Inyecta herramientas (tools) cuando OpenCode las envía rotas
4. Normaliza mensajes (tool_calls, content arrays)
5. Gestiona VRAM de la GPU (libera KV cache cuando supera el 75%)
6. Soporta streaming (SSE) y no-streaming

### Puertos

| Componente | Puerto |
|------------|--------|
| Ollama API | `11434` |
| Proxy Ollama | `4000` |

### Funcionamiento interno

```
OpenCode → http://localhost:4000/v1 (proxy) → http://localhost:11434/api/chat (Ollama)
```

### Workaround de tools (corazón del proxy)

```python
# Detectar bug #34892: function.name undefined
if not fn.get("name"):
    needs_injection = True
    reason = "tools con function.name vacío (bug #34892)"

if needs_injection:
    body["tools"] = _tools_cache  # Inyecta tools de fallback
```

El proxy tiene **15 herramientas predefinidas** de fallback (read, write, edit, bash, grep, glob, list_files, task, todowrite, question, fetch, websearch, search_files, etc.) y además descubre herramientas MCP automáticamente.

### Variables de entorno para Ollama

Del archivo `.env`:

```bash
OLLAMA_API_KEY=ollama        # (ya retiradas del .env actual)
OLLAMA_PROXY_PORT=4000
```

> ⚠️ Estas variables ya **no existen** en el `.env` activo (se retiraron al abandonar Ollama
> y migrar a LM Studio). Se conservan aquí solo como referencia histórica.

---

## Configuración LiteLLM

### Archivo: `~/.config/opencode/litellm-config.yaml` (eliminado)

> ⚠️ Este archivo **ya no existe** en el sistema (se retiró al abandonar Ollama). Se documenta aquí solo como referencia histórica.

LiteLLM servía como **capa de abstracción** para usar modelos de Ollama con interfaz OpenAI-compatible. Definía 5 modelos:

```yaml
model_list:
  - model_name: modelo-llama3.1
    litellm_params:
      model: ollama/llama3.1:8b
      api_base: http://localhost:11434

  - model_name: modelo-gemma4
    litellm_params:
      model: ollama/gemma4:e4b
      api_base: http://localhost:11434

  - model_name: modelo-deepseek-r1
    litellm_params:
      model: ollama/deepseek-r1:8b
      api_base: http://localhost:11434

  - model_name: modelo-deepseek-v4-flash
    litellm_params:
      model: ollama/deepseek-v4-flash-stock:latest
      api_base: http://localhost:11434

  - model_name: modelo-qwen3.5
    litellm_params:
      model: ollama/qwen3.5:9b
      api_base: http://localhost:11434
```

| Modelo LiteLLM | Modelo Ollama | Uso |
|----------------|---------------|-----|
| `modelo-llama3.1` | `llama3.1:8b` | Texto general |
| `modelo-gemma4` | `gemma4:e4b` | Texto ligero |
| `modelo-deepseek-r1` | `deepseek-r1:8b` | Razonamiento |
| `modelo-deepseek-v4-flash` | `deepseek-v4-flash-stock:latest` | Rápido |
| `modelo-qwen3.5` | `qwen3.5:9b` | Tool calling |

---

## Modelos disponibles en Ollama

Modelos que estaban instalados cuando Ollama se usaba (vía `ollama list`; **el 16/12/2026 ya no quedan en disco**):

| Modelo | Tamaño | Propósito |
|--------|--------|-----------|
| `llama3.1:8b` | ~4.7 GB | Texto general |
| `gemma4:e4b` | ~2.5 GB | Ligero/eficiente |
| `deepseek-r1:8b` | ~4.9 GB | Razonamiento |
| `deepseek-v4-flash-stock:latest` | ~4.1 GB | Respuesta rápida |
| `qwen3.5:9b` | ~5.2 GB | Tool calling (con funciones) |

---

## Flujo de funcionamiento

### Si estuviera activo:

1. **OpenCode** envía petición a `http://localhost:4000/v1/chat/completions`
2. **Proxy** recibe la petición, inspecciona las tools
3. **Proxy** detecta si las tools vienen rotas (bug #34892) y las inyecta
4. **Proxy** normaliza los mensajes (arrays de content, tool_calls)
5. **Proxy** reenvía a `http://localhost:11434/api/chat`
6. **Ollama** procesa con el modelo solicitado
7. **Proxy** recibe la respuesta, la envuelve en formato OpenAI, y la devuelve a OpenCode

### Gestión de VRAM:

- Cada 2 respuestas, el proxy consulta `nvidia-smi`
- Si la VRAM supera el 75%, libera la KV cache del modelo
- Esto evita saturaciones en generaciones largas

---

## Problemas conocidos

### Bug #34892 de `@ai-sdk/openai-compatible`

- **Problema:** El SDK serializa `function.name` como `undefined` en las tool calls
- **Síntoma:** OpenCode envía tools sin nombre de función
- **Solución (proxy):** El proxy detecta la ausencia de nombre y reemplaza TODAS las tools con su propio cache de herramientas
- **Solución (LM Studio):** Se usa `@ai-sdk/openai-compatible` v3.0.7 con el proxy `lmstudio-proxy.py` que no tiene este problema porque LM Studio maneja las tools correctamente

### Modelos de razonamiento (deepseek-r1)

- El proxy **no fuerza** `reasoning_effort=none` para no bloquear modelos con razonamiento interno
- Si se usa deepseek-r1, el thinking del modelo puede devolverse como contenido

---

## Comandos útiles

```bash
# Ver modelos disponibles en Ollama
ollama list

# Iniciar el proxy manualmente
python3 ~/Config/opencode/ollama-proxy.py 4000

# Probar el proxy
curl http://localhost:4000/v1/models

# Liberar modelo de la VRAM
ollama run qwen3.5:9b ""

# Ver VRAM
nvidia-smi
```

---

> **Nota:** Actualmente el modelo por defecto es **`opencode-go/deepseek-v4.1-flash`** (nube); en el perfil local el motor es **Strata** (`:8090`) y **LM Studio** (`:1234` + proxy `4001`) solo se levanta bajo petición (`LMSTUDIO=1 ocv` o `start-lmstudio.sh`). La configuración de Ollama se mantiene como respaldo histórico.
