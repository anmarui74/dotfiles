# 📋 Los Tres Perfiles de `opencode.json`

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| 📁 Perfiles | 26/07/2026 · rev. 16/12/2026 | Antonio |

> Perfiles local / cloud / activo, MCPs y proveedores

---

## 📑 Índice


1. [Descripción general](#descripción-general)
2. [Perfil activo (`opencode.json`)](#perfil-activo)
3. [Perfil local (`opencode-local.json`)](#perfil-local)
4. [Perfil cloud (`opencode-cloud.json`)](#perfil-cloud)
5. [Comparativa de perfiles](#comparativa)
6. [Archivo `opencode.jsonc`](#archivo-opencodejsonc)
7. [Cambio entre perfiles](#cambio-entre-perfiles)
8. [Explicación detallada de cada sección](#explicación-de-secciones)

---

## Descripción general

Existen **tres archivos** de configuración para OpenCode, más un archivo complementario:

| Archivo | Propósito |
|---------|-----------|
| `opencode.json` | **Perfil por defecto** - Todos los MCPs y agentes activos |
| `opencode-local.json` | Perfil **local** - Solo MCPs esenciales |
| `opencode-cloud.json` | Perfil **cloud** - Todos los MCPs, sin agente local |
| ~~`opencode.jsonc`~~ | ~~Configuración de shell~~ (obsoleto, ver sección 6) |

Los tres archivos están en `~/.config/opencode/`. Cada perfil se activa con **su propio lanzador** vía `OPENCODE_CONFIG`. **Nada se copia nunca sobre `opencode.json`** (el antiguo `switch-mcp-profile.sh`, que sobrescribía `opencode.json`, está ELIMINADO desde el 18/08/2026).

| Lanzador | Config | Agente local | MCPs | Motor local (VRAM) |
|----------|--------|--------------|------|--------------------|
| `ocv` / `opencode` | `opencode.json` | ✅ activo (primario) | Todos | ❌ ninguno por defecto (`STRATA=1` para Strata) |
| `ocv-local` / `opencode-local` | `opencode-local.json` | ✅ activo (primario) | Esenciales | **Strata** `:8090` (`STRATA=1` en el lanzador) |
| `ocv-cloud` / `opencode-cloud` | `opencode-cloud.json` | ❌ desactivado | Todos | ❌ No carga modelo (`SKIP_LMSTUDIO=1`) |

> ⚠️ **Un motor cada vez (16/11/2026):** con Strata en pie la VRAM queda en ~400 MiB libres
> (usa ~15,6 de 16 GB), así que el 9B de LM Studio no cabe. `ocv`/`opencode` no cargan nada;
> `ocv-local`/`opencode-local` usan **Strata** (perfil local, `STRATA=1`) y el 9B se pide con `LMSTUDIO=1`.
> ⚠️ **Servicio compartido (17/11/2026):** `opencode-serve` carga siempre la base `opencode.json`,
> así que con el servicio en marcha estos perfiles solo cambian **motor y modelo** de la sesión;
> MCPs, `permissions`, `compaction` y `policies` los decide la base.
> Detalle en
> [`11-qwen-flash-next-local.md`](11-qwen-flash-next-local.md#arranque-bajo-petición-16112026).

> 🔴 **El servicio compartido manda (17/11/2026).** `opencode-serve`
> (`opencode serve --service`, :49374) **no hereda `OPENCODE_CONFIG`** y carga siempre la base
> `opencode.json`. Los perfiles se aplican enteros solo con `opencode run --standalone` o
> contra un servicio dedicado (`--server <url>`). En la práctica `ocv-local`/`ocv-cloud`
> cambian **motor y modelo**, pero los MCPs, `permissions`, `compaction` y `policies` los
> decide el servicio con la base. No fijar `OPENCODE_CONFIG` en el servicio con
> `opencode service set env …`: afectaría a todos los clientes.

### 🧬 Herencia: el perfil activo es la base (11/09/2026)

OpenCode **fusiona** todos los archivos de configuración (el global `opencode.json` y
luego el `OPENCODE_CONFIG` del perfil). Por eso `opencode.json` actúa como **base común**:

- `opencode.json` define TODO lo compartido: `shell`, `model`, `agents.title.model`,
  `permissions`, `providers` (NVIDIA + LM Studio + Flash-Next/Strata, incluida la `whitelist`), `mcp.servers`,
  `agents` y las descripciones de los agentes. Usa la **sintaxis canónica de V2**.
- `opencode-local.json` y `opencode-cloud.json` contienen **solo lo que difiere** de la
  base; el resto se **hereda** automáticamente.

Ventaja: cambiar los `permissions` o la `whitelist` de NVIDIA solo requiere tocar
`opencode.json`. Antes estaban duplicados en los tres archivos (~330 líneas redundantes).

> ⚠️ Los perfiles **no son autónomos**: se lanzan siempre junto al global
> (`~/.config/opencode/opencode.json`). Si se copiara solo `opencode-local.json` a otro
> sistema sin el global, faltarían `permissions`, `providers`, etc.
>
> 📌 **Sintaxis V2 (19/09/2026):** los 3 perfiles usan las claves de la wiki V2
> (`providers`, `agents`, `permissions`, `mcp.servers`, `system`, `disabled`). V2 también
> acepta las claves V1 (`provider`, `agent`, `permission`, `mcp` plano…) y las migra
> automáticamente, pero ya no se usan. ⚠️ El schema público `opencode.ai/config.json` aún
> solo valida las claves V1: el editor puede marcar las V2 como desconocidas.

---

## Perfil activo

### Archivo: `~/.config/opencode/opencode.json`

Perfil por defecto (para `ocv` / `opencode`). Tiene **todos los agentes activos** (build, plan, local, cloud, NVIDIA, multimodal, flashnext y strata) y los **5 MCP**, con `filesystem` y `sequential_thinking` desactivados (17 herramientas MCP por petición).

```json
{
  "$schema": "https://opencode.ai/config.json",
  "shell": "/usr/bin/zsh",
  "update": "disable",
  "instructions": [
    "/home/antonio/.config/opencode/instructions/contexto-extra.md"
  ],
  "model": "opencode-go/deepseek-v4.1-flash",
  "default_agent": "cloud",
  "permissions": [
    {
      "action": "edit",
      "resource": "*",
      "effect": "ask"
    },
    {
      "action": "shell",
      "resource": "*",
      "effect": "ask"
    },
    {
      "action": "shell",
      "resource": "sudo *",
      "effect": "deny"
    },
    {
      "action": "shell",
      "resource": "pkexec *",
      "effect": "allow"
    }
  ],
  "agents": {
    "title": {
      "model": "opencode-go/deepseek-v4.1-flash"
    },
    "build": {
      "model": "opencode-go/deepseek-v4.1-flash"
    },
    "plan": {
      "model": "opencode-go/deepseek-v4.1-flash"
    },
    "local": {
      "description": "Agente local - Qwen 3.8 Q6_K optimizado (80k contexto)",
      "mode": "primary",
      "model": "local/qwen3.8-9b"
    },
    "cloud": {
      "description": "Agente cloud predeterminado - DeepSeek V4.1 Flash vía OpenCode Go: pipeline diario de código y agentic coding",
      "mode": "primary",
      "model": "opencode-go/deepseek-v4.1-flash",
      "permissions": [
        {
          "action": "subagent",
          "resource": "*",
          "effect": "allow"
        }
      ]
    },
    "nvidia": {
      "description": "Agente NVIDIA - NVIDIA Nemotron 3.5 Super VL 120B A12B: multimodal (texto + imagen), tool calling nativo y ~95 tok/s, gratis vía NIM. Actualizado el 24/10/2026 (antes Nemotron 3 Ultra 550B A55B). Usable como primario (Shift+Tab) y como subagente delegado por DeepSeek",
      "mode": "all",
      "model": "nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b"
    },
    "multimodal": {
      "description": "Agente multimodal - MiMo V2.6 Flash (Xiaomi, omnimodal texto + imagen + audio + vídeo, 1M de contexto). Usable como primario (Shift+Tab) y como subagente delegado. Actualizado el 16/11/2026 (audio y vídeo confirmados)",
      "mode": "all",
      "model": "opencode-go/mimo-v2.6-flash"
    },
    "flashnext": {
      "description": "Agente Qwen3.8-Flash-Next vía llama.cpp (respaldo de Strata). MoE 125B/6B activos, visión activa. Requiere arrancar manualmente con qwen-flash.",
      "model": "flashnext/qwen3.8-flash-next"
    },
    "strata": {
      "description": "Agente Strata (motor principal local). Qwen4-35B-A3B Compact o Qwen3.8-Flash-Next IQ3_XXS, según el modelo cargado en :8090. Usar strata-switch para cambiar.",
      "model": "strata/qwen4-35b-a3b-compact"
    }
  },
  "providers": {
    "nvidia": {
      "whitelist": [
        "nvidia/nemotron-3.5-bolt-e4b",
        "nvidia/nemotron-3.5-lightning-30b-a3b",
        "nvidia/nemotron-3.5-super-vl-120b-a12b",
        "nvidia/nemotron-3-ultra-550b-a55b",
        "qwen/qwen4-35b-a3b",
        "thinkingmachines/inkling-2-mini"
      ],
      "models": {
        "nvidia/nemotron-3.5-bolt-e4b": {
          "modelID": "nvidia/nemotron-3.5-bolt-e4b",
          "name": "Nemotron 3.5 Bolt E4B",
          "capabilities": {
            "tools": true,
            "input": [
              "text"
            ],
            "output": [
              "text"
            ]
          },
          "limit": {
            "context": 131072,
            "output": 32768
          }
        },
        "qwen/qwen4-35b-a3b": {
          "modelID": "qwen/qwen4-35b-a3b",
          "name": "Qwen4 35B A3B",
          "capabilities": {
            "tools": true,
            "input": [
              "text",
              "image"
            ],
            "output": [
              "text"
            ]
          },
          "limit": {
            "context": 1048576,
            "output": 32768
          }
        },
        "thinkingmachines/inkling-2-mini": {
          "modelID": "thinkingmachines/inkling-2-mini",
          "name": "Inkling 2 Mini",
          "capabilities": {
            "tools": true,
            "input": [
              "text",
              "image"
            ],
            "output": [
              "text"
            ]
          },
          "limit": {
            "context": 1048576,
            "output": 32768
          }
        }
      },
      "settings": {
        "timeout": 600000,
        "chunkTimeout": 180000
      },
      "body": {
        "temperature": 1,
        "top_p": 0.95
      }
    },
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
          "capabilities": {
            "tools": true,
            "input": [
              "text"
            ],
            "output": [
              "text"
            ]
          },
          "limit": {
            "context": 81920,
            "output": 8192
          }
        }
      }
    },
    "flashnext": {
      "name": "Qwen3.8-Flash-Next (llama.cpp local)",
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": {
        "baseURL": "http://127.0.0.1:1919/v1",
        "apiKey": "local",
        "timeout": 900000,
        "chunkTimeout": 180000
      },
      "models": {
        "qwen3.8-flash-next": {
          "name": "Qwen3.8-Flash-Next IQ3_XXS (local)",
          "capabilities": {
            "tools": true,
            "input": [
              "text",
              "image"
            ],
            "output": [
              "text"
            ]
          },
          "limit": {
            "context": 65536,
            "output": 8192
          }
        }
      }
    },
    "strata": {
      "name": "Strata (Qwen local)",
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": {
        "baseURL": "http://127.0.0.1:8090/v1",
        "apiKey": "local",
        "timeout": 900000,
        "chunkTimeout": 180000
      },
      "models": {
        "qwen4-35b-a3b-compact": {
          "name": "Qwen4-35B-A3B Compact (Strata)",
          "capabilities": {
            "tools": true,
            "input": [
              "text",
              "image"
            ],
            "output": [
              "text"
            ]
          },
          "limit": {
            "context": 131072,
            "output": 32768
          }
        },
        "qwen3.8-flash-next-iq3_xxs": {
          "name": "Qwen3.8-Flash-Next IQ3_XXS (Strata)",
          "capabilities": {
            "tools": true,
            "input": [
              "text",
              "image"
            ],
            "output": [
              "text"
            ]
          },
          "limit": {
            "context": 131072,
            "output": 32768
          }
        }
      }
    }
  },
  "mcp": {
    "servers": {
      "context7": {
        "type": "remote",
        "url": "https://mcp.context7.com/mcp"
      },
      "filesystem": {
        "type": "local",
        "command": [
          "npx",
          "-y",
          "@modelcontextprotocol/server-filesystem",
          "/home/antonio"
        ],
        "disabled": true
      },
      "memory": {
        "type": "local",
        "command": [
          "npx",
          "-y",
          "@modelcontextprotocol/server-memory"
        ],
        "environment": {
          "MEMORY_FILE_PATH": "/home/antonio/.config/opencode/data/memory/memory.jsonl"
        }
      },
      "fetch": {
        "type": "local",
        "command": [
          "node",
          "/home/antonio/.config/opencode/mcp-fetch-fix.js"
        ]
      },
      "sequential_thinking": {
        "type": "local",
        "command": [
          "npx",
          "-y",
          "@modelcontextprotocol/server-sequential-thinking"
        ],
        "disabled": true
      }
    }
  },
  "compaction": {
    "auto": true,
    "keep": {
      "tokens": 8000
    },
    "buffer": 600000
  },
  "watcher": {
    "ignore": [
      "modelos/**",
      "MEGA/**",
      "Descargas/**",
      "**/node_modules/**",
      "**/.git/**",
      ".cache/**",
      ".local/share/**",
      ".local/state/**",
      "Config/opencode/backups/**"
    ]
  },
  "tool_output": {
    "max_lines": 1000,
    "max_bytes": 32768
  }
}
```

> 🔄 **Actualizaciones:** las gestiona **CachyOS/pacman** (`opencode` y `opencode-desktop-bin`).
> `"update": "disable"` evita que el updater interno de OpenCode compita con pacman o avise de
> versiones que aún no están empaquetadas.

---

### Archivo: `~/.config/opencode/opencode-local.json`

```json
{
  "$schema": "https://opencode.ai/config.json",
  "default_agent": "strata",
  "model": "strata/qwen4-35b-a3b-compact",
  "compaction": {
    "keep": {
      "tokens": 8000
    },
    "buffer": "15%",
    "background": false
  },
  "mcp": {
    "servers": {
      "context7": {
        "type": "remote",
        "url": "https://mcp.context7.com/mcp",
        "disabled": true
      },
      "sequential_thinking": {
        "type": "local",
        "command": [
          "npx",
          "-y",
          "@modelcontextprotocol/server-sequential-thinking"
        ],
        "disabled": true
      }
    }
  },
  "agents": {
    "title": {
      "model": "strata/qwen4-35b-a3b-compact"
    }
  }
}
```

> 📌 Para desactivar un servidor MCP en V2 hay que **repetir su definición completa** con
> `"disabled": true` (un override parcial `{"disabled": true}` se descarta al fusionar).

---

## Perfil cloud

### Archivo: `~/.config/opencode/opencode-cloud.json`

Perfil para `ocv-cloud` / `opencode-cloud`. Hereda los MCP de la base (`context7`, `memory` y
`fetch` activos; `filesystem` y `sequential_thinking` desactivados) y tiene el agente
local **desactivado** (`agents.local.disabled: true`). Como el modelo local no se va a
usar, el agente oculto `title` apunta a la nube (`agents.title.model` =
`opencode-go/deepseek-v4.1-flash`) y el lanzador no carga el modelo en VRAM (`SKIP_LMSTUDIO=1`).

Solo contiene lo que **difiere** de `opencode.json` (el resto se hereda):

```json
{
  "$schema": "https://opencode.ai/config.json",
  "default_agent": "cloud",
  "model": "opencode-go/deepseek-v4.1-flash",
  "policies": [
    {
      "action": "provider.use",
      "resource": "local",
      "effect": "deny"
    }
  ],
  "agents": {
    "title": {
      "model": "opencode-go/deepseek-v4.1-flash"
    },
    "local": {
      "description": "Agente local desactivado en perfil cloud",
      "disabled": true
    }
  }
}
```

Diferencias respecto a `opencode.json` (por defecto):
- `policies`: bloquea el provider propio `local` (LM Studio por el proxy del puerto 4001)
  con `action: provider.use` → `effect: deny` (sustituye al antiguo `disabled_providers`;
  desde el 22/10/2026 usa la clave raíz `policies`, porque la wiki V2 marca
  `experimental.policies` como deprecada).
  > ⚠️ Hasta el 17/11/2026 había una segunda entrada con `resource: "lmstudio"`: era
  > **inerte**, porque ese ID no existe (los providers reales son `nvidia`, `local`,
  > `flashnext`, `strata`, `opencode-go`). Se eliminó.
- `agents.title.model`: el agente oculto `title` apunta a la nube en `opencode.json` y en cloud (`opencode-go/deepseek-v4.1-flash`); en el perfil local apunta a **Strata** (`strata/qwen4-35b-a3b-compact`, 15/12/2026 23:38; antes `strata/qwen3.8-flash-next-iq3_xxs`). En la base ya no usa `local/qwen3.8-9b` desde el 09/12/2026 (dependía de un LM Studio apagado)
- Agente `local`: `disabled: true` (en `opencode.json` es el agente activo)

---

## Comparativa

| Aspecto | `opencode.json` (defecto) | Local | Cloud |
|---------|---------------------------|-------|-------|
| **Agentes** | `build`, `plan`, `local`, `cloud`, `nvidia` (all), `multimodal` (all), `flashnext`, `strata`, `title` | `build`, `plan`, `local`, `cloud`, `nvidia` (all), `multimodal` (all), `flashnext`, `strata`, `title` | `build`, `plan`, `cloud`, `nvidia` (all), `multimodal` (all), `flashnext`, `strata`, `title` (hereda; `local` desactivado) |
| **Agente principal** | `cloud` (OpenCode Go) | `strata` (Qwen3.8-Flash-Next IQ3_XXS o Qwen4-35B-A3B según lo cargado en `:8090`) | `cloud` (OpenCode Go) |
| **Agente local** | ✅ activo | ✅ activo | ❌ desactivado |
| **Modelo cloud** | ✅ OpenCode Go (deepseek-v4.1-flash) | ✅ OpenCode Go (deepseek-v4.1-flash) | ✅ OpenCode Go (deepseek-v4.1-flash) |
| **Agente NVIDIA** | ✅ primario/subagente Nemotron 3.5 Super VL 120B | ✅ primario/subagente Nemotron 3.5 Super VL 120B | ✅ primario/subagente Nemotron 3.5 Super VL 120B |
| **Agente multimodal** | ✅ primario/subagente MiMo V2.6 Flash (`opencode-go/mimo-v2.6-flash`) | ✅ primario/subagente (heredado de global) | ✅ primario/subagente (heredado de global) |
| **Agentes Flash-Next/Strata** | ✅ `flashnext` + `strata` heredados | ✅ heredados (requieren el servidor local encendido) | ⚠️ heredados (requieren el servidor local encendido; **no** están denegados todavía) |
| **context7** | ✅ | ❌ | ✅ |
| **filesystem** | 🔴 desactivado | 🔴 | 🔴 |
| **memory** | ✅ | ✅ | ✅ |
| **fetch** | ✅ | ✅ | ✅ |
| **sequential_thinking** | 🔴 desactivado | ❌ | 🔴 |
| **LSPs** | ❌ (V2 no los ejecuta; bloque `lsp` retirado) | — | — |
| **Motor local (VRAM)** | ❌ ninguno por defecto (`STRATA=1` para Strata) | ✅ Strata `:8090` (perfil local) | ❌ No carga |
| **Uso típico** | Uso general con todo activo | Tareas locales sin internet (Strata; el 9B solo con `LMSTUDIO=1`) | Todo en la nube, sin ocupar VRAM |

### ¿Cuándo usar cada perfil?

| Perfil | Cuándo usarlo |
|--------|--------------|
| **`opencode.json` (defecto)** | Uso general: todos los agentes y MCPs disponibles, **sin motores locales por defecto** (Strata solo con `STRATA=1`, `ocv-local` o `strata-switch`). |
| **Local** | Cuando trabajes offline con **Strata** (`:8090`, 128K, `default_agent: strata`). Menos MCPs activos (`context7` y `sequential_thinking` desactivados; el 9B solo con `LMSTUDIO=1`). |
| **Cloud** | Cuando necesites toda la potencia (documentación, razonamiento estructurado y modelos en la nube) sin ocupar VRAM con el modelo local. |

---

## Archivo `opencode.jsonc` (OBSOLETO desde 10/08/2026)

### Archivo: `~/.config/opencode/opencode.jsonc`

> ⚠️ **Ya no se usa.** El shell se define en la **base** (`opencode.json`) con `"shell": "/usr/bin/zsh"`; `opencode-local.json` y `opencode-cloud.json` no lo redeclaran (lo heredan al fusionar). El `opencode.jsonc` quedó como resto de una versión anterior y se eliminó del backup el 10/08/2026.

Define el **shell** que usa OpenCode para ejecutar comandos bash. En este caso, `/usr/bin/zsh` (Z shell).

---

## Cambio entre perfiles

### Lanzadores (desde el 18/08/2026)

Cada perfil se activa con **su propio lanzador** (definidos en `~/.zshrc`). Usan la
variable `OPENCODE_CONFIG` de OpenCode, que carga el archivo indicado **sin copiar
nada sobre `opencode.json`**.

```bash
# Perfil por defecto
ocv                        # o: opencode

# Perfil local (MCPs esenciales, carga modelo en VRAM)
ocv-local                  # o: opencode-local

# Perfil cloud (todos los MCPs, sin modelo local en VRAM)
ocv-cloud                  # o: opencode-cloud
```

### ¿Cómo funciona?

El lanzador exporta `OPENCODE_CONFIG` apuntando al archivo del perfil:

```zsh
function ocv-cloud() {
    script -q -f -c "OPENCODE_CONFIG=$HOME/.config/opencode/opencode-cloud.json \
        SKIP_LMSTUDIO=1 REAL_OPENCODE=/usr/bin/opencode \
        /home/antonio/.local/bin/opencode $*" /dev/null 2>&1
}
```

- `OPENCODE_CONFIG` carga el perfil indicado (OpenCode lo fusiona sobre la global).
- `SKIP_LMSTUDIO=1` hace que `start-opencode-server.sh` **no cargue el modelo local** en VRAM.
- El antiguo `switch-mcp-profile.sh` (que copiaba local/cloud sobre `opencode.json`) está **ELIMINADO**.

> ⚠️ **Importante:** Los cambios de config requieren reiniciar OpenCode para que surtan efecto.

---

## Explicación de secciones

### `$schema`
Esquema de validación JSON. OpenCode lo usa para autocompletado y validación.

### `model` (raíz)
Modelo por defecto de la sesión: `opencode-go/deepseek-v4.1-flash` en base/cloud y `strata/qwen4-35b-a3b-compact` en local (15/12/2026 23:38; antes `strata/qwen3.8-flash-next-iq3_xxs`). Se añadió el **21/09/2026** para fijarlo explícitamente.

### `agents.title.model` (antes `small_model`)
Modelo del agente oculto `title`, usado para tareas **ligeras** (título de sesión, resúmenes rápidos, clasificaciones): `opencode-go/deepseek-v4.1-flash` en base/cloud (desde el 09/12/2026; antes, `local/qwen3.8-9b`, que fallaba con LM Studio apagado) y `strata/qwen4-35b-a3b-compact` en local (16/12/2026; antes `strata/qwen3.8-flash-next-iq3_xxs`). Sustituye a la clave V1 `small_model` (canonizado el 21/09/2026).

### `agents.<id>.system` — ⚠️ sustituye, no añade
La doc V2 (*Agents → System*) es explícita: un `system` no vacío **reemplaza el prompt base** de OpenCode
(las reglas del harness, la guía de herramientas y el bloque `# Your Model`). Los `AGENTS.md`, skills y
referencias se siguen añadiendo aparte. Por eso `build`, `plan` y `multimodal` **no** declaran `system`:
su comportamiento específico va en `AGENTS.md` o en una skill (`analisis-multimodal`). Si en el futuro se
añade un `system` a un agente, hay que asumir esa pérdida o replicar lo esencial a mano.

### `instructions` — ✅ viva (corregido el 17/11/2026)
En **V2.3.0 y posteriores (2.5.1)** `instructions` **sí se carga**: es una clave del esquema raíz («Additional
paths or URLs supplying ambient instructions») y tiene sección propia en la doc oficial.
Acepta rutas, globs y URLs; se suma a los `AGENTS.md` autodescubiertos.
⚠️ **No** declarar ahí `AGENTS.md`: ya se cargan los dos (el global y el de `$HOME`) y se
duplicaría el contenido en cada petición.
Uso actual: `instructions/contexto-extra.md`, un resumen breve del entorno que además es lo
que muestra el bloque «Instrucciones» de la barra lateral (`sidebar-mimo`).
⚠️ **Hay que declararlo con ruta absoluta** (`/home/antonio/.config/opencode/instructions/contexto-extra.md`):
las relativas se resuelven contra el proyecto y se ignoran en silencio (comprobado el 17/11/2026
con una sesión real: con ruta relativa no se cargaba; con absoluta, sí).
> 📌 Se retiró el 19/09/2026 creyendo que era inerte; la comprobación del 17/11/2026 contra el
> esquema y el binario (2.3.0, y sigue igual en 2.5.1) demostró lo contrario.

### `default_agent`
Agente que se usa por defecto cuando no se especifica otro.

### `permissions` (sintaxis V2; antes `permission`)
Lista **ordenada** de reglas `{action, resource, effect}`. Gana la **última** que coincida:

```json
"permissions": [
  { "action": "edit",   "resource": "*",        "effect": "ask" },
  { "action": "shell",  "resource": "*",        "effect": "ask" },
  { "action": "shell",  "resource": "sudo *",   "effect": "deny" },
  { "action": "shell",  "resource": "pkexec *", "effect": "allow" }
]
```

- `action`: `edit`, `shell` (antes `bash`), `read`, `subagent` (antes `task`), `skill`, etc.
- `resource`: comando, ruta o ID sobre el que se actúa.
- `effect`: `allow`, `ask` o `deny`.

> 📌 Esta sección vive solo en `opencode.json` (global); `opencode-local.json` y
> `opencode-cloud.json` la **heredan** por fusión.

### `agents` (sintaxis V2; antes `agent`)
Define agentes (personas/modos del asistente):

- **build:** Agente especial para tareas de construcción (lee AGENTS.md al inicio). Usa **`opencode-go/deepseek-v4.1-flash`** como modelo explícito (desde el 18/08/2026 como DeepSeek V4 Flash; hoy V4.1 Flash)
- **plan:** Agente especial para planificación (lee AGENTS.md al inicio)
- **local:** Agente local, usa el modelo Qwen 3.8 Q6_K vía LM Studio (puerto 4001). Es **primario** en el perfil activo y en el perfil local; **desactivado** (`disabled: true`) en el perfil cloud
- **cloud:** Agente principal del perfil activo, usa **OpenCode Go** (`opencode-go/deepseek-v4.1-flash`). Desde el **09/09/2026** tiene la regla `{ "action": "subagent", "resource": "*", "effect": "allow" }`, lo que le permite **delegar automáticamente** a los subagentes (nvidia, multimodal, general, explore)
- **nvidia:** `mode: all` (primario y subagente), usa por defecto **NVIDIA Nemotron 3.5 Super VL 120B A12B** (`nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b`) desde el **24/10/2026** (antes Nemotron 3 Ultra 550B A55B). Multimodal (texto + imagen), tool calling nativo y ~95 tok/s. DeepSeek lo invoca automáticamente para código pesado
- **multimodal:** `mode: all` (solo en `opencode.json`; heredado por fusión en local y cloud), usa **MiMo V2.6 Flash** (`opencode-go/mimo-v2.6-flash`, Xiaomi, omnimodal, 1M de contexto) desde el 07/11/2026 (antes MiMo V2.5). **Desde el 09/12/2026 no lleva `system`**: ese campo sustituye el prompt base de OpenCode, así que la guía de análisis (OCR, storyboard de vídeo, transcripciones con marcas de tiempo) vive en la skill `analisis-multimodal` y el agente conserva el prompt nativo y el bloque `# Your Model`. (Antes usaba `opencode-go/deepseek-v4.1-flash#multimodal`.)
- **flashnext:** agente local para **Qwen3.8-Flash-Next 125B MoE** servido con **llama.cpp** (`flashnext/qwen3.8-flash-next`, puerto 1919). Descripción añadida el 16/12/2026; requiere el servidor local encendido. Heredado por fusión en local y cloud
- **strata:** agente local servido con **Strata** en el puerto 8090. Define `model: strata/qwen4-35b-a3b-compact` (16/12/2026) y descripción; en la práctica responde con el modelo que esté cargado en `:8090` (Qwen4-35B-A3B Compact o Qwen3.8-Flash-Next IQ3_XXS), sea cual sea el id pedido. **Motor principal desde el 25/10/2026** (A/B real: turno de agente 21,2 s vs 89,5 s de llama.cpp). Cambio entre modelos: `strata-switch compact|iq3xxs|status`. 📄 Manual: `11-qwen-flash-next-local.md`

Campos por agente: `system` para el prompt (antes `prompt`), `model`
(`provider/model`, con `#variante` opcional), `permissions` (antes `permission`) y
`mode` (`primary` / `subagent` / `all`).

### `providers` (sintaxis V2; antes `provider`)
Proveedores de modelos. Configurados:

- **local** (LM Studio, provider propio):
  - **Paquete:** `@opencode/ai/providers/openai-compatible`
  - **URL:** `http://localhost:4001/v1` (proxy local)
  - **Modelo:** `qwen3.8-9b`
  - **Límites:** 81.920 tokens de contexto, 8.192 de salida
  - **Tools:** Habilitadas

- **nvidia** (cloud, desde el **18/08/2026**):
  - **Modelo agente:** `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b` (NVIDIA Nemotron 3.5 Super VL 120B A12B; desde el **24/10/2026**; antes Ultra 550B A55B)
  - **Whitelist:** **6 modelos** operativos (rev. **16/12/2026**): `nvidia/nemotron-3.5-bolt-e4b`, `nvidia/nemotron-3.5-lightning-30b-a3b`, `nvidia/nemotron-3.5-super-vl-120b-a12b`, `nvidia/nemotron-3-ultra-550b-a55b`, `qwen/qwen4-35b-a3b` y `thinkingmachines/inkling-2-mini`. El check del 16/12/2026 retiró `mistralai/mistral-large-4-1t-a52b` (**HTTP 410 Gone**) y marcó dos **candidatos** para revisión manual: `qwen/qwen4-35b-a3b` (104,7 tok/s, tool calling OK) y `thinkingmachines/inkling-2-mini` (34,4 tok/s, tool calling OK), que se revisaron esa tarde con la metodología y se **añadieron al whitelist** (6 modelos): 3 pasadas con `qwen/qwen4-35b-a3b` a 82,6 tok/s de mediana (82,6 / 102,0 / 54,3) y `thinkingmachines/inkling-2-mini` a 107,2 (124,1 / 107,2 / 31,8), tool calling 3/3 en ambos; los tres descartados del chequeo se confirmaron (404 sin endpoint de chat y 7,7 tok/s de mediana); `nemotron-3.5-bolt-e4b` (HTTP 400) y `nemotron-3-ultra-550b-a55b` (HTTP 000) dieron respuesta inesperada y se mantienen. Su entrada en `providers.nvidia.models` se eliminó también el 16/12/2026 (el plugin `nvidia-filter` solo admite lo que está en el whitelist). El check del 01/12/2026 retiró `meta/muse-glimmer-30b` (**HTTP 410 Gone**, fin de vida). Antes, el 28/11/2026, retiró `meta/llama-3.2-11b-vision-instruct` (410 Gone, fin de vida el 05/11/2026). Histórico: el 24/10/2026 salieron `nemotron-3-super-120b-a12b` (404), `openai/gpt-oss-20b` (8 tok/s) y `nemotron-3-nano-omni` (503); entró `nemotron-3.5-bolt-e4b`. Vive en `providers.nvidia.whitelist`: V2 **ignora** esta clave (no tiene equivalente V2) y la aplica el plugin `nvidia-filter`. Desde el **17/11/2026 la lista vive solo en `opencode.json`**: el plugin lee `OPENCODE_CONFIG` y cae a la base, y el servicio compartido siempre usa la base; `check-nvidia-whitelist.sh` escribe ahí (backup en `data/backups/opencode.json.bak`) y **re-embebe el heredoc `JSONEOF` del instalador** para que `check-setup-completo.sh` no aborte el backup.
  - **Parámetros:** `providers.nvidia.body` = `{temperature: 1, top_p: 0.95}`. ⚠️ V2 **descarta** `temperature`/`top_p` a nivel de agente; hay que ponerlos en el provider, el modelo o una variante.
  - **API Key:** `nvapi-*` (en `auth.json` de OpenCode)
  - **Endpoint:** `https://integrate.api.nvidia.com/v1`
  - ⚠️ **Nota 18/08/2026:** `z-ai/glm-5.2` estaba saturado (HTTP 429) por rate limit de NVIDIA. **Retirado el 05/09/2026** (HTTP 410 Gone, fin de vida el 21/08/2026)
  - **Verificación 05/09/2026:** de los 22 modelos del whitelist original, 14 fueron retirados (HTTP 410 Gone, end of life entre el 21/08 y el 03/09/2026) y se eliminaron. Se probaron los modelos nuevos del catálogo NVIDIA (81 totales) midiendo velocidad real y tool calling: todos descartados (lentos <6 tok/s, sin tool calling o sin endpoint de chat HTTP 404). La lista quedó en **7 modelos** tras retirar `minimaxai/minimax-m3` el 11/09/2026 (antes 8).
- **flashnext:** proveedor local **Qwen3.8-Flash-Next 125B MoE** (6B activos, arquitectura `qwen4_exp`) servido con **llama.cpp** compilado a mano en `~/src/llama.cpp/build/bin/llama-server` (CUDA, sm_89): endpoint `http://127.0.0.1:1919/v1`, modelo `qwen3.8-flash-next`, 65536/8192, tools + visión. LM Studio no lo ofrece ni permite los ajustes que lo hacen usable (`--fit-target`, `--spec-type ngram-mod`, mmap perezoso)
- **strata:** motor local **Strata** en `http://127.0.0.1:8090/v1` (el 8080 está ocupado por otro servicio) con **dos modelos instalados** en el provider (16/12/2026): `qwen4-35b-a3b-compact` (Qwen4-35B-A3B Compact, preset `compact-128k`, 3 slots, 128-166 tok/s) y `qwen3.8-flash-next-iq3_xxs` (Qwen3.8-Flash-Next IQ3_XXS de ISTA-DASLab, preset `iq3xxs-128k`, 1 slot por DFlash2, 73-107 tok/s). Ambos con contexto **131 072** y salida **32 768** (16/12/2026; antes 8192), tools + texto/imagen. **Solo cabe uno a la vez** y Strata responde con el que esté cargado aunque se pida el otro id; se cambia con `strata-switch compact|iq3xxs|status` (`~/.local/bin/strata-switch`) y luego se elige en `/models` de la TUI. **Motor principal desde el 25/10/2026** tras prueba A/B real (turno de agente 21,2 s vs 89,5 s; decode 80-95 tok/s). `flashnext` queda como respaldo. 📄 Manual: `11-qwen-flash-next-local.md`

#### 🏆 Ranking y metodología de selección de modelos NVIDIA (05/09/2026)

> **Criterio principal:** un modelo solo es útil en OpenCode si soporta **tool calling** (llamada a herramientas: bash, edición, búsqueda...). Un modelo sin tools o que genere a menos de ~10 tok/s es inutilizable como agente. Se priorizó la velocidad sobre otras características: no sirve un modelo que tarda minutos en responder.

**Metodología (verificación en vivo contra `https://integrate.api.nvidia.com/v1`):**

1. **Catálogo:** se consultó `GET /v1/models` (81 modelos disponibles, sin paginación; `limit=1000` confirma el mismo total).
2. **HTTP 200 real:** se envió una petición `POST /chat/completions` real a cada candidato. Los modelos listados en el catálogo pero sin endpoint de chat desplegado devuelven **HTTP 404** (unos 30) → descartados.
3. **Velocidad:** generación real de ~180 tokens con `max_tokens` amplio (no limitado a 5) midiendo `tokens/segundo` reales. Los que no llegan a ~10 tok/s se descartan (inutilizables como agente).
4. **Tool calling:** petición con `tools: [get_current_time]` y `tool_choice: auto`. Se exige que la respuesta contenga `tool_calls` reales.
5. **Reintento de sobrecarga:** los que fallaron con timeout / 429 / 503 / 500 se reintentaron con más margen antes de decidir.

**Resultado del ranking — revisión completa del 24/10/2026 (7 modelos entonces; hoy 6, rev. 16/12/2026):**

| # | Modelo | Velocidad | Tool calling | Veredicto |
|---|--------|-----------|--------------|-----------|
| 1 | `nvidia/nemotron-3.5-super-vl-120b-a12b` | **93,8 tok/s** | ✅ | ⭐⭐⭐⭐⭐ *(agente nvidia desde el 24/10/2026 · multimodal texto+imagen)* |
| 2 | `nvidia/nemotron-3.5-lightning-30b-a3b` | 81,1 tok/s | ✅ | ⭐⭐⭐⭐⭐ |
| 3 | `nvidia/nemotron-3.5-bolt-e4b` | 53,9 tok/s | ✅ | ⭐⭐⭐⭐ *(añadido el 24/10/2026)* |
| 4 | ~~`meta/llama-3.2-11b-vision-instruct`~~ | 39,4 tok/s | ✅ | ❌ **retirado el 07/11/2026** (HTTP 410 Gone) |
| 5 | `nvidia/nemotron-3-ultra-550b-a55b` | 35,0 tok/s | ✅ | ⭐⭐⭐⭐ *(agente nvidia del 24/09 al 24/10/2026)* |
| 6 | ~~`meta/muse-glimmer-30b`~~ | 11,1 tok/s | ✅ | ❌ **retirado el 01/12/2026** (HTTP 410 Gone) |
| 7 | ~~`mistralai/mistral-large-4-1t-a52b`~~ | 6,8-26,4 tok/s | ✅ | ❌ **retirado el 16/12/2026** (HTTP 410 Gone) *(estuvo del 28/11 al 16/12/2026)* |
| 8 | `thinkingmachines/inkling-2-mini` | 107,2 tok/s de mediana (3 pasadas) | ✅ | ⭐⭐⭐⭐ *(añadido el 16/12/2026; medición de la revisión, no de la del 24/10)* |
| 9 | `qwen/qwen4-35b-a3b` | 82,6 tok/s de mediana (3 pasadas) | ✅ | ⭐⭐⭐⭐ *(añadido el 16/12/2026 · multimodal texto+imagen)* |

> ⚠️ **16/12/2026:** el check quincenal retiró `mistralai/mistral-large-4-1t-a52b` (**HTTP 410 Gone**)
> → el whitelist bajó a 4 modelos. Ese chequeo marcó como **candidatos** (revisión manual)
> `qwen/qwen4-35b-a3b` (104,7 tok/s, tool calling OK) y `thinkingmachines/inkling-2-mini`
> (34,4 tok/s, tool calling OK); descartó `nvidia/nemotron-3.5-decision-8b` y
> `perplexity-ai/pplx-decider-v1.3` (404 sin chat) y `thinkingmachines/inkling-2-small`
> (6,8 tok/s, bajo el mínimo). `nemotron-3.5-bolt-e4b` (HTTP 400) y `nemotron-3-ultra-550b-a55b`
> (HTTP 000) se mantuvieron por ser respuestas inesperadas. Los candidatos NO se añaden solos:
> revisados esa tarde con la metodología (3 pasadas; medianas de 82,6 y 107,2 tok/s; tool calling
> 3/3 en ambos), los dos **entraron en el whitelist** por orden de Antonio → quedan **6 modelos**.
>
> ⚠️ **01/12/2026:** `meta/muse-glimmer-30b` devolvió **HTTP 410 Gone** y se eliminó del whitelist
> → quedan **5 modelos**. El script ya re-embebe el heredoc del instalador, así que la bajada no
> rompe el `sync-opencode.sh` (antes eso abortaba el backup).
>
> ⚠️ **07/11/2026:** `meta/llama-3.2-11b-vision-instruct` devolvió **HTTP 410 Gone**
> («reached its end of life on 2026-11-05») y se eliminó del whitelist
> → quedaron **6 modelos**. El mismo chequeo marcó como **candidato** `mistralai/mistral-large-4-1t-a52b`
> (21,4 tok/s, tool calling OK), **añadido al whitelist el 28/11/2026** tras revalidarlo.

> 📊 **Metodología aplicada el 24/10/2026 a los 8 modelos de entonces + 1 candidato:** HTTP 200
> real, generación de ~200 tokens para medir velocidad (mínimo 10 tok/s) y tool calling con
> `tool_choice: auto`. Los dudosos se **reintentaron** antes de decidir (3 mediciones).

**Salieron de la whitelist el 24/10/2026:**

| Modelo | Motivo | ¿Recuperable? |
|--------|--------|---------------|
| `nvidia/nemotron-3-super-120b-a12b` | **HTTP 404**: NVIDIA ya no expone endpoint de chat | No (retirado por NVIDIA) |
| `openai/gpt-oss-20b` | **8,0 tok/s** estables (8,1 / 8,0 / 4,6 en 3 mediciones): por debajo del mínimo de 10. Antes daba 34,2 tok/s | Sí, si vuelve a rendir |
| `nvidia/nemotron-3-nano-omni-30b-a3b-reasoning` | **HTTP 503 en 2 de 3 intentos** de tool calling (el tercero funcionó a 46,1 tok/s): inestable para agente | Sí, cuando estabilice |

> 💡 **`models` explícito para `bolt-e4b` (24/10/2026):** el catálogo de `models.dev` está
> desactualizado para NVIDIA y no conoce este modelo (recién publicado), así que estaba en la
> whitelist pero **no aparecía en `/models`**. Se define a mano en `providers.nvidia.models`
> con `modelID`, `capabilities` (tools, text) y `limit` (128k contexto / 32k salida —
> **límites estimados**: el endpoint `/v1/models` de NVIDIA no los publica). Verificado:
> aparece en `opencode models` y responde con `opencode run --model nvidia/nvidia/nemotron-3.5-bolt-e4b`.
>
> 🆕 **Añadidos el 16/12/2026:** `qwen/qwen4-35b-a3b` e `thinkingmachines/inkling-2-mini` tampoco están en
> el catálogo de `models.dev`, así que se declaran también a mano en `providers.nvidia.models` con
> `modelID`, `name`, `capabilities` (tools, texto+imagen) y `limit` (**contexto 1 048 576 = 1M**, salida
> **32 768**). El contexto y la multimodalidad salen del catálogo de NVIDIA y de la ficha de Inkling 2 Mini
> (`model_type: vlm` en Qwen; ambos aceptan imagen, confirmado con una petición real); el output de 32 768
> es el mismo criterio que el resto del provider. Validación en vivo: tool calling y visión OK en los dos.

> ⚠️ **Histórico:** `minimaxai/minimax-m3` fue retirado por NVIDIA (HTTP 410 Gone, EOL el
> 09/09/2026). El mismo retirado se eliminó también de los perfiles de MiMoCode, que mantienen
> esta misma lista.

**Modelos nuevos del catálogo probados y descartados (05/09/2026):**

| Modelo | Motivo del descarte |
|--------|---------------------|
| `mistralai/mistral-nemotron` | 6 tok/s + sin tool calling |
| `moonshotai/kimi-k3` | 0,9–2,4 tok/s + sin tools |
| `google/gemma-4-31b-it` | 2,2 tok/s + timeout |
| `deepseek-ai/deepseek-v4-flash-0731` | 1 tok/s (inútil como agente) |
| `deepseek-ai/deepseek-v4-pro-0813` | timeout |
| `meta/llama-3.2-90b-vision-instruct` | timeout |
| `poolside/laguna-xs-2.1` | 0,1 tok/s |
| ~30 modelos más (01-ai, mistralai, ibm, google, etc.) | HTTP 404 (sin endpoint de chat) |

**Retirados del whitelist original (410 Gone, end of life):** `z-ai/glm-5.2`, `openai/gpt-oss-120b`, `stepfun-ai/step-3.7-flash`, `thinkingmachines/inkling`, `meta/llama-3.1-8b-instruct`, `meta/llama-3.1-70b-instruct`, `meta/llama-3.3-70b-instruct`, `nvidia/llama-3.3-nemotron-super-49b-v1` y `v1.5`, `nvidia/nemotron-3-nano-30b-a3b`, `nvidia/nemotron-mini-4b-instruct`, `nvidia/nemotron-nano-12b-v2-vl`, `nvidia/nvidia-nemotron-nano-9b-v2`, `nvidia/llama-3.1-nemotron-nano-vl-8b-v1`.

> 💡 **Conclusión:** el catálogo `models.dev` que integra OpenCode está desactualizado para NVIDIA (listaba modelos ya retirados). Por eso el `whitelist` manual es necesario: evita que aparezcan modelos muertos (410) en el selector `/models`.

#### 🐞 Bug histórico de V2: `prompt_cache_key` — RESUELTO en 2.0.4+ (verificado 05/10/2026)

OpenCode V2 (2.0.3) enviaba el parámetro `prompt_cache_key` en **todas** las peticiones Chat Completions a proveedores OpenAI-compatibles. La API de NVIDIA NIM no lo soporta y rechazaba la petición:

```
HTTP 400 · Validation: Unsupported parameter(s): `prompt_cache_key`
```

Esto dejaba inutilizables casi todos los modelos NVIDIA (muse-glimmer, los 4 nemotron…) hasta el punto de necesitar un proxy local que eliminaba el parámetro.

| Dato | Valor |
|------|-------|
| Reporte | issue [#49240](https://github.com/anomalyco/opencode/issues/49240) (abierto el 15/09/2026) |
| Duplicado de | [#45113](https://github.com/anomalyco/opencode/issues/45113) |
| Fix | PR [#49121](https://github.com/anomalyco/opencode/pull/49121) — `feat(ai): allowlist prompt_cache_key sending per provider` (merge 15/09/2026) |
| Mecanismo | Chat Completions **omite** `prompt_cache_key` salvo `compatibility.supportsPromptCacheKey` (por defecto: off) |
| Versión mínima | **2.0.4+** |
| Cierre oficial | 05/10/2026 por `rekram1-node` («Any version 2.0.4 or later has fix») |

**Verificación end-to-end (05/10/2026, OpenCode v2.0.22, Nemotron 3 Ultra 550B):**

| Prueba | Resultado |
|--------|-----------|
| API NVIDIA **con** `prompt_cache_key` | 🔴 HTTP 400 `Unsupported parameter(s)` |
| API NVIDIA **sin** el parámetro | ✅ HTTP 200 |
| `opencode run --standalone --model nvidia/nvidia/nemotron-3-ultra-550b-a55b "di OK"` | ✅ responde `OK 👍` (exit 0) |
| Intercepción del body real del provider `nvidia` (proxy local) | ✅ `prompt_cache_key`, `prompt_cache_retention`, `safety_identifier` y `store` **AUSENTES**; solo `messages`, `model`, `stream`, `stream_options`, `temperature`, `top_p` |

> ✅ **Conclusión:** el bug está corregido y **operativo**. El whitelist NVIDIA (hoy **6 modelos**, rev. 16/12/2026) funciona sin el error de `prompt_cache_key`. Se retiró el vigilante `check-nvidia-prompt-cache.sh` + su timer/service systemd (17/09/2026).

> 🔧 **Truco de diagnóstico:** para interceptar las peticiones del provider `nvidia` built-in basta con `providers.nvidia.settings.baseURL` apuntando a un proxy local. El path de `prompts/` se resuelve relativo al directorio del archivo indicado en `OPENCODE_CONFIG` (si el config está en `/tmp`, copiar `prompts/` allí o da `ConfigInvalidError`).

### `lsp` — ❌ retirado (V2)

**V2 no ejecuta servidores de lenguaje** (ni diagnósticos ni herramientas LSP). Por eso el bloque
`lsp` se **retiró** de `opencode.json` el **16/09/2026**; queda copia en
`~/Config/opencode/legacy/lsp-block-v1.json` por si una V2 futura lo recupera.

Para tipos/lint en V2 se usan comandos de terminal: `basedpyright`, `tsc --noEmit`, `cargo clippy`,
`go vet ./...`, `shellcheck`, `yamllint`, `jq empty`…

> 📚 **Histórico (V1):** V1 sí lanzaba 11 servidores LSP (basedpyright, clangd, rust-analyzer,
> typescript-language-server, gopls, vscode-json-language-server, yaml-language-server,
> bash-language-server, marksman) definidos en `opencode.json` y heredados por local/cloud.

### `mcp.servers` (sintaxis V2; antes `mcp` plano)
Servidores MCP (Model Context Protocol), bajo `mcp.servers`. Cada uno proporciona **herramientas** que el modelo puede usar:

| MCP | Tipo | Comando/URL | Qué hace |
|-----|------|-------------|----------|
| **context7** | Remote | `https://mcp.context7.com/mcp` | Documentación técnica actualizada |
| **filesystem** | Local | `@modelcontextprotocol/server-filesystem` | Leer/escribir archivos — **desactivado en la base el 09/12/2026** (duplicaba las herramientas nativas de V2) |
| **memory** | Local | `@modelcontextprotocol/server-memory` | Grafo de conocimiento persistente |
| **fetch** | Local | `mcp-fetch-fix.js` (proxy de `mcp-fetch-server`) | Obtener contenido web (HTML, Markdown, texto, JSON, YouTube) |
| **sequential_thinking** | Local | `@modelcontextprotocol/server-sequential-thinking` | Razonamiento estructurado paso a paso — **desactivado en la base el 09/12/2026** (se usaba poco y ocupaba esquema en cada petición) |

> 🩹 **Fix MCP fetch (11/09/2026):** el servidor `mcp-fetch-server` (zcaceres/fetch v1.1.2) declara la capability `resources` sin implementarla y responde `-32601` (Method not found), lo que OpenCode registra como *"failed to get resources"*. Para conservar las 6 tools y eliminar el warning se usa el proxy `~/.config/opencode/mcp-fetch-fix.js`, que arranca `npx -y mcp-fetch-server` y quita la clave `resources` del mensaje `initialize`. El maintainer del servidor lo considera "expected behavior" (issue #26), así que no se corrige upstream.

### 🌐 context7: el único MCP remoto (carrera de arranque) — ✅ corregido 25/10/2026

**context7** es el **único MCP remoto** de la configuración (los otros cuatro, fetch/filesystem/
memory/sequential_thinking, son servidores **por proceso**: OpenCode los lanza localmente y no
necesitan red). Por eso era **el único que fallaba** al arrancar el equipo, y el fallo era
**silencioso**: la sesión funcionaba con 4 MCPs y solo faltaba context7.

**La causa: una carrera de arranque.** Al encender, `systemd-resolved`, `NetworkManager` y
`opencode-serve.service` se levantan casi a la vez (el servidor arranca en ~2 s). En ese instante
`systemd-resolved` todavía está cambiando al servidor DNS de reserva (`9.9.9.9`) y todavía no
resuelve dominios externos.

⚠️ **Los `After=network-online.target` / `Wants=network-online.target` de las unidades de usuario
son decorativos**: ese target **no existe** en el manager de usuario (`systemctl --user` lo
desconoce), así que no ordenan nada.

| Paso | Qué ocurre | Evidencia en el log |
|------|------------|---------------------|
| 1 | `opencode-serve` arranca con el DNS aún sin preparar | arranque a los ~2 s del encendido |
| 2 | El DNS aún cambia al servidor de reserva | `Switching to fallback DNS server 9.9.9.9` |
| 3 | El primer intento de conectar context7 falla | `getaddrinfo EAI_AGAIN mcp.context7.com` (`errno: -3001`) |
| 4 | OpenCode hace **1 solo reintento** y desiste | `level=ERROR message="mcp connect failed" server=context7` |
| 5 | El fallo queda **cacheado por directorio**: toda sesión abierta en ese directorio se queda sin context7 hasta reiniciar el servicio | se repetía en **todos** los arranques del 25/10/2026 |

**El arreglo: un drop-in que espera a que el DNS responda** antes de lanzar el servidor.

```bash
~/.config/systemd/user/opencode-serve.service.d/10-esperar-red.conf
```

```ini
[Service]
ExecStartPre=/bin/sh -c 'for i in $(seq 1 30); do if getent hosts mcp.context7.com >/dev/null 2>&1 && ip -4 route show default | grep -q .; then exit 0; fi; sleep 2; done; exit 0'
```

| Detalle | Valor |
|---------|-------|
| Margen | 30 intentos × 2 s = **60 s** |
| Comprueba | que `mcp.context7.com` resuelve **y** que hay ruta por defecto (`ip -4 route show default`) |
| Si aun así no hay red | sale con **`exit 0`**: nunca bloquea el servicio (context7 se reintentará al primer uso) |
| Plantilla imitada | `~/.config/systemd/user/hermes-gateway.service.d/10-esperar-red.conf` (mismo patrón ya probado) |
| Embebido en el instalador | heredoc `OCSERVEDROPINEOF` de `setup-opencode-completo.sh` |
| Verificado por | `check-setup-completo.sh` (entrada `systemd opencode-serve drop-in 10-esperar-red.conf`) |

**Verificación tras aplicarlo** (25/10/2026):

```bash
systemctl --user daemon-reload && systemctl --user restart opencode-serve.service
opencode mcp list          # -> ✓ context7 connected (y los otros 4 ✓)
journalctl --user -u opencode-serve.service -b | grep ExecStartPre
```

```log
ExecStartPre exit code 0 (pid=42846, status=0)
timestamp=2026-10-25T11:47:56Z message="mcp connected" server=context7 tools=2 directory=/home/antonio
```

> 🔎 **Por qué NO se usó `"timeout": 60000` en `mcp.servers.context7`:** la opción existe
> (`McpRemoteConfig` admite `type`, `url`, `enabled`, `headers`, `oauth`, `timeout`; por defecto
> 30 000 ms), pero el fallo no es de tiempo de espera: es una **resolución DNS que falla de
> inmediato** (`EAI_AGAIN`) y se cachea. Más timeout no evita el reintento único. Descartado.

> 🧹 **Deriva cerrada el 25/10/2026:** `check-setup-completo.sh` (el verificador que corre en cada
> backup) y el verificador embebido en el instalador tenían **listas distintas** de archivos a
> comprobar. El verificador activo **no comprobaba** `opencode-serve.service`, `lmstudio-proxy.service`
> ni `qwen-model-load.service` (y por eso pasó desapercibido que la unidad activa llevaba comentarios
> que el heredoc no tenía); el heredoc embebido del instalador se había quedado **desfasado** respecto
> al script activo (le faltaban `opencode-go-proxy.py`, `inject-go-provider.py`, `notify-failure@.service`
> y el control de antigüedad de manuales). Ambas listas se han unificado: ahora **59/59 heredocs**
> (32 de `archivos` + 27 de `extra_archivos`) se comparan 1:1 y el propio `check-setup-completo.sh` se re-embebe en el instalador, así que las tres
> copias (activa · respaldo `sesion-opencode/` · heredoc del setup) quedan idénticas.

### `compaction`, `tool_output` y `experimental` — ⏱️ anti-cuelgue (07/11/2026, rev. 01/12/2026)

Añadidos al `opencode.json` global (heredados por local y cloud) tras medir por qué la TUI
se quedaba **con el spinner girando sin texto**:

| Clave | Valor | Por qué |
|---|---|---|
| `compaction.auto` | `true` | Compactación automática al llenarse la ventana (viene por defecto; se declara explícito) |
| `compaction.buffer` | `600000` | Tokens **libres** antes de compactar. En la nube (1M) compacta a **~400k**; en ventanas menores que 600k (Strata 131 072, 9B 81 920) el valor se ignora y se aplica el **15 % por defecto** (Strata compacta a ~111k) |
| `compaction.keep.tokens` | `8000` | Tramos recientes que se conservan junto al resumen (por defecto 15.000). Con un modelo de 64k, 15k de cola dejaban **~900 tokens** de margen y encadenaban compactaciones |
| `tool_output.max_lines` | `1000` | Recorta salidas de herramientas (por defecto 2.000 líneas) → el contexto crece más lento |
| `tool_output.max_bytes` | `32768` | Ídem en bytes (por defecto 51.200) |

> 📌 **Rev. 01/12/2026 — valores reales del JSON.** El manual decía `buffer: "40%"`, `max_lines: 400`
> y `max_bytes: 8192`: eran valores antiguos. El 40 % se probó del 07/11 al 24/11 para forzar la
> compactación antes de los contextos de 600k (ver la medición de abajo).
>
> 📌 **Rev. 09/12/2026 — buffer en tokens.** Se sustituye `"20%"` por **`600000` tokens** porque el
> porcentaje se recalcula con la ventana real de 1M y volvía a compactar a ~800k, justo lo que la
> medición del 07/11 desaconseja. Con un número fijo, la nube compacta a ~400k y los modelos locales
> (ventana menor de 600k) caen al 15 % por defecto, que es lo que ya buscaba `opencode-local.json`.

> ⚠️ **Rev. 17/11/2026 — `experimental.background_compaction` eliminado.** Esa clave **no existe**
> en el esquema de 2.3.0 (`opencode.ai/config.json`): es inerte. La canónica es
> `compaction.background` (por defecto `true`), que se deja sin declarar para no cambiar el
> comportamiento de la nube.
>
> 🧩 **Ventanas pequeñas (Strata).** `buffer` es **global**: no se puede fijar por modelo
> (`providers.<x>.settings.compaction` solo admite `type`). Por eso el perfil local
> (`opencode-local.json`) sobrescribe con `buffer: "15%"`, `keep.tokens: 8000` y
> `background: false`. Con la ventana antigua de 64k, el 40 % reservaba 26.214 tokens y, con
> keep 15k, tras cada compactación solo quedaban ~900 tokens antes de volver a compactar.
>
> ✅ **17/11/2026: Strata pasa a 128K.** El KV de este modelo cuesta ~11 KB/token en `int8`
> (45 KB en fp32), así que 131.072 tokens caben con *streaming* de KV (32.768 celdas en VRAM +
> 1,55 GiB en RAM fijada). Con esa ventana el 20 % del perfil base compacta a **104.858** y el
> 15 % del local a **111.411**: ya no hace falta una calibración especial para 64k, y el margen
> tras compactar pasa de ~900 tokens a decenas de miles.

> 📊 **Motivo (mediciones del 07/11/2026 sobre 3.657 turnos con `deepseek-v4.1-flash`):**
> la espera hasta el primer token crece con el tamaño del contexto — p95 de **17,0 s** por
> debajo de 100k tokens, **29,3 s** entre 300–600k y **100,4 s** por encima de 600k (máximo
> 208,3 s el 22/10/2026). El 22,8 % de los turnos corría con más de 300k tokens. Con el buffer
> al 40 % esos contextos de 600k+ dejaban de producirse. Con `600000` tokens (rev. 09/12/2026) la
> compactación llega a ~400k en la nube, por debajo del tramo de 600k+ que provoca las esperas de
> ~100 s. Si hiciera falta compactar aún antes, subir el número (p. ej. `700000` → compacta a 300k).

> 📖 Docs: https://opencode.ai/docs/config/#compaction · `/models` (variantes de esfuerzo
> `#low`/`#high`/`#max` del modelo, aún **no** modificadas: se dejó el esfuerzo por defecto).

### Dependencias npm

### Archivo: `~/.config/opencode/package.json`

El `package.json` activo está **vacío** (solo `{}`): el binario de OpenCode ya
resuelve sus propias dependencias y los plugins locales no necesitan paquetes npm
en la config activa.

```json
{}
```

`package-lock.json` es un **resto histórico**: nació cuando se instalaba el SDK
`@opencode-ai/plugin` (última versión anotada, `1.18.8`) y **hoy está vacío** —
`lockfileVersion 3` con `"packages": {}` (regenerado el 06/10/2026). **No es
necesario**: el `package.json` activo está en `{}`, el binario de OpenCode resuelve
sus propias dependencias y **ambos archivos se excluyen del backup**
(`backup-opencode.sh` aplica `--exclude=package.json` y `--exclude=package-lock.json`).
Se conserva solo como testimonio de aquella instalación; se puede borrar sin efectos.

| Archivo | Estado | Propósito |
|---------|--------|-----------|
| `package.json` | `{}` (vacío) | Sin dependencias npm en la config activa |
| `package-lock.json` | **Vacío** (`lockfileVersion 3`, `"packages": {}`) | Resto histórico, no se usa ni se respalda |

> 📌 El `package.json` no incluye `@ai-sdk/*` ni `@renjfk/opencode-voice`: los SDK de AI
> los resuelve el propio binario de OpenCode, y el plugin de voz
> `opencode-voice-modified` es una copia local (no se instala desde npm).
