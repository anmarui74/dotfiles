# 📋 Los Perfiles de OpenCode en Windows
Perfiles global, local y cloud, agentes, MCPs y proveedores en OpenCode V2

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Activo (V2 · OpenCode 2.5.1 · 3 perfiles) | 10/09/2026 · rev. 16/12/2026 | Antonio |

> Config activa en `C:\Users\anmarui74\.config\opencode\`. Los perfiles usan la **sintaxis canónica V2** (`agents`, `providers`, `permissions`, `mcp.servers`) y se activan por lanzador con `OPENCODE_CONFIG_DIR` + `--standalone`.

---

## 📑 Índice

1. [Descripción general](#descripción-general)
2. [Perfil global (`opencode.jsonc`)](#perfil-global-opencodejsonc)
3. [Perfil local (`opencode-local.json`)](#perfil-local-opencode-localjson)
4. [Perfil cloud (`opencode-cloud.json`)](#perfil-cloud-opencode-cloudjson)
5. [Comparativa de perfiles](#comparativa-de-perfiles)
6. [Lanzadores (cambio entre perfiles)](#lanzadores-cambio-entre-perfiles)
7. [Agentes](#agentes)
8. [Proveedores](#proveedores)
9. [Ranking y metodología NVIDIA](#ranking-y-metodología-nvidia)
10. [MCPs](#mcps)
11. [Permisos](#permisos)
12. [LSP](#lsp)
13. [Dependencias npm](#dependencias-npm)

---

## Descripción general

OpenCode **V2 (2.5.1)** no soporta `OPENCODE_CONFIG`: la configuración se resuelve por **directorios** — `%ProgramData%\opencode` (sistema), `~\.config\opencode` (global) y los `opencode.json(c)` del árbol del proyecto, fusionados por precedencia. Para usar un perfil alternativo se apunta la variable **`OPENCODE_CONFIG_DIR`** al directorio que contiene su `opencode.jsonc` y se arranca el CLI con **`--standalone`** (servidor privado). Sin `--standalone` el proceso se conecta al **servidor en segundo plano** ya arrancado y usa la config de *ese* servidor, ignorando la variable.

Hay **tres archivos** en `C:\Users\anmarui74\.config\opencode\`, todos en formato V2:

| Archivo | Propósito |
|---------|-----------|
| `opencode.jsonc` | **GLOBAL / base común** · agente `cloud` por defecto · agentes, proveedores, MCPs y `lsp` |
| `opencode-local.json` | **LOCAL** · agente `local` (Qwen 3.8 en LM Studio) · MCP esencial (`memory`) y `lsp` |
| `opencode-cloud.json` | **CLOUD estricto** · agente `cloud` · bloquea los providers `lmstudio` y `local`, desactiva el agente local y mantiene `lsp` |

Cada perfil se activa con **su propia función de PowerShell**, que prepara un directorio de perfil (`~\.config\opencode-profiles\<perfil>\`) y lo selecciona con `OPENCODE_CONFIG_DIR` + `--standalone`.

| Función | JSON de origen | Directorio de config | Agente por defecto | LM Studio | MCPs | LSP |
|---------|----------------|----------------------|--------------------|-----------|------|-----|
| `ocv` | `opencode.jsonc` | `%USERPROFILE%\.config\opencode` (global) | `cloud` | ✅ Carga modelo | Todos (2) | ✅ || `ocv-local` | `opencode-local.json` | `%USERPROFILE%\.config\opencode-profiles\local` | `local` (Qwen local) | ✅ Carga modelo | 1 esencial | ✅ |
| `ocv-cloud` | `opencode-cloud.json` | `%USERPROFILE%\.config\opencode-profiles\cloud` | `cloud` | ❌ No carga | Todos (2) | ✅ |

Cada directorio de perfil contiene su `opencode.jsonc` (**fusión de la base + el JSON canónico del perfil**, regenerada en cada arranque), `tui.json`, `cli.json` (barra lateral propia y plugin de voz con sus atajos, `Ctrl+Q` incluido) y `AGENTS.md` (copia de las reglas globales, ver nota de 2.5.0 más abajo), y **junctions** a `plugins\`, `voice\`, `scripts\`, `prompts\`, `data\` y `node_modules\` del directorio global.

> 🖥️ **App de escritorio en cloud (09/12/2026):** la variable de usuario `OPENCODE_CONFIG_DIR` apunta a `~\.config\opencode-profiles\cloud`, así la **app de escritorio** (que hereda el entorno del usuario y no tiene ajuste propio de directorio) arranca siempre en cloud estricto. `ocv` fuerza el directorio global y usa `--standalone` para no heredarla; `ocv-local` y `ocv-cloud` ya fijan su propio perfil.

> 🔄 **Cambio del 03/10/2026:** la V1 de escritorio (winget) se sustituyó por la **app de escritorio V2** (NSIS desde `opencode.ai/download`, instalada en `%LOCALAPPDATA%\Programs\ai.opencode.desktop`). Al aceptar esquema V2, se unificaron los tres perfiles en V2 y se añadió `lsp` a todos (comando Python corregido a `basedpyright`).

---

## Perfil global

### Archivo: `C:\Users\anmarui74\.config\opencode\opencode.jsonc`

**Base común** de todos los perfiles. Define la `shell`, los agentes, los proveedores (nvidia + local), los MCPs y los permisos. Agente por defecto: `cloud`.

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "shell": "powershell.exe",
  "model": "opencode-go/deepseek-v4.1-flash",
  "default_agent": "cloud",
  "timezone": "Europe/Madrid",
  "update": "auto",
  "watcher": {
    "ignore": [
      "node_modules/**",
      "**/node_modules/**",
      ".git/**",
      "**/.git/**",
      "AppData/**",
      "MEGA/**",
      ".lmstudio/**",
      ".cache/**",
      ".local/**",
      ".config/opencode/data/**",
      "dist/**",
      "build/**",
      "**/*.gguf",
      "OneDrive/**",
      "**/.venv/**",
      "**/venv/**",
      "**/__pycache__/**",
      "**/target/**",
      "**/.pytest_cache/**"
    ]
  },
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
      "effect": "deny"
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
      "description": "Agente NVIDIA - NVIDIA Nemotron 3.5 Super VL 120B (A12B): tool calling nativo, gratis vía NIM. Predeterminado del agente nvidia desde el 24/10/2026 (antes Nemotron 3 Ultra 550B). Usable como primario (Shift+Tab) y como subagente delegado por DeepSeek",
      "mode": "all",
      "model": "nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b"
    },
    "multimodal": {
      "description": "Agente multimodal - MiMo-V2.6-Flash (OpenCode Go): omnimodal, contexto largo. Usable como primario (Shift+Tab) y como subagente delegado",
      "mode": "all",
      "model": "opencode-go/mimo-v2.6-flash",
      "system": "Eres un asistente multimodal experto. Analiza imágenes, screenshots y documentos junto con el texto. Para contextos largos, resume, extrae key points y responde con referencias precisas."
    }
  },
  "providers": {
    "nvidia": {
      "models": {
        "minimaxai/minimax-m3.1-flash": {},
        "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning": {},
        "nvidia/nemotron-3-ultra-550b-a55b": {},
        "nvidia/nemotron-3.5-lightning-30b-a3b": {},
        "nvidia/nemotron-3.5-super-vl-120b-a12b": {},
        "poolside/laguna-xs-2.1": {},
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
        "stepfun-ai/step-5-preview": {},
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
        "chunkTimeout": 60000
      },
      "body": {
        "temperature": 1,
        "top_p": 0.95
      }
    },
    "local": {
      "name": "LM Studio (Qwen 3.8)",
      "env": [
        "LMSTUDIO_API_KEY"
      ],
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
            "context": 80000,
            "output": 8192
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
      "memory": {
        "type": "local",
        "command": [
          "npx",
          "-y",
          "@modelcontextprotocol/server-memory"
        ],
        "environment": {
          "MEMORY_FILE_PATH": "C:/Users/anmarui74/.config/opencode/data/memory/memory.jsonl"
        }
      }
    }
  },
  "lsp": {
    "python": {
      "command": [
        "npx",
        "-y",
        "basedpyright",
        "--stdio"
      ],
      "extensions": [
        ".py",
        ".pyw"
      ]
    },
    "typescript": {
      "command": [
        "npx",
        "-y",
        "typescript-language-server",
        "--stdio"
      ],
      "extensions": [
        ".ts",
        ".tsx",
        ".js",
        ".jsx",
        ".mjs",
        ".cjs"
      ]
    },
    "json": {
      "command": [
        "npx",
        "-y",
        "vscode-json-languageserver",
        "--stdio"
      ],
      "extensions": [
        ".json",
        ".jsonc"
      ]
    },
    "yaml": {
      "command": [
        "npx",
        "-y",
        "yaml-language-server",
        "--stdio"
      ],
      "extensions": [
        ".yaml",
        ".yml"
      ]
    },
    "bash": {
      "command": [
        "npx",
        "-y",
        "bash-language-server",
        "start"
      ],
      "extensions": [
        ".sh",
        ".bash"
      ]
    },
    "go": {
      "command": [
        "C:/Users/anmarui74/go/bin/gopls.exe"
      ],
      "extensions": [
        ".go"
      ]
    },
    "rust": {
      "command": [
        "C:/Users/anmarui74/.cargo/bin/rust-analyzer.exe"
      ],
      "extensions": [
        ".rs"
      ]
    },
    "c": {
      "command": [
        "C:/Program Files/LLVM/bin/clangd.exe"
      ],
      "extensions": [
        ".c",
        ".h"
      ]
    },
    "cpp": {
      "command": [
        "C:/Program Files/LLVM/bin/clangd.exe"
      ],
      "extensions": [
        ".cpp",
        ".hpp",
        ".cc",
        ".cxx"
      ]
    },
    "markdown": {
      "command": [
        "C:/Users/anmarui74/AppData/Local/Programs/marksman/marksman.exe",
        "server"
      ],
      "extensions": [
        ".md",
        ".markdown"
      ]
    }
  },
  "compaction": {
    "auto": true,
    "background": true,
    "keep": {
      "tokens": 15000
    },
    "buffer": "20%"
  },
  "tool_output": {
    "max_lines": 1500,
    "max_bytes": 32768
  }
}
```

> 🧠 **Compactación y contexto (revisión del 02/12/2026 sobre 2.4.3):** `compaction.buffer: "20%"` deja libre el 20 % de la ventana antes de compactar (con 1M de contexto, compacta hacia los 800k; se bajó del 40 % para perder menos detalle); `keep.tokens: 15000` conserva la conversación reciente junto al resumen; `tool_output.max_lines: 1500` / `max_bytes: 32768` acotan la salida de las herramientas sin truncar de más (se subió de 400/8192, que obligaba a releer); `compaction.background: true` escribe el resumen en segundo plano sin pausar la sesión. Desde OpenCode 2.4.3 la antigua `experimental.background_compaction` ya no existe en el esquema. Detalle en `nota-para-windows-ajuste-contexto.md`.

> 🧹 **Watcher (09/12/2026):** como el *Location* habitual es la home entera (`C:\Users\anmarui74`), `watcher.ignore` excluye `node_modules`, `.git`, `AppData`, `MEGA`, `OneDrive`, `.lmstudio`, `.cache`, `.local`, los datos de OpenCode, `dist`/`build`, `*.gguf` y los artefactos de Python/Rust (`.venv`, `venv`, `__pycache__`, `.pytest_cache`, `target`). Así el vigilante no recorre la sincronización de OneDrive/MEGA ni los modelos.

---

## Perfil local

### Archivo: `C:\Users\anmarui74\.config\opencode\opencode-local.json`

Perfil para `ocv` / `ocv-local`. Solo contiene **lo que difiere** de la base: el agente por defecto, el modelo y los MCPs esenciales. `Initialize-OcvProfileDir` lo fusiona con la base en cada arranque, porque OpenCode V2 no hereda la configuración global cuando se usa `OPENCODE_CONFIG_DIR`.

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "shell": "powershell.exe",
  "default_agent": "local",
  "model": "local/qwen3.8-9b",
  "mcp": {
    "servers": {
      "context7": {
        "type": "remote",
        "url": "https://mcp.context7.com/mcp",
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
          "MEMORY_FILE_PATH": "C:/Users/anmarui74/.config/opencode/data/memory/memory.jsonl"
        }
      }
    }
  },
  "lsp": {
    "python": {
      "command": [
        "npx",
        "-y",
        "basedpyright",
        "--stdio"
      ],
      "extensions": [
        ".py",
        ".pyw"
      ]
    },
    "typescript": {
      "command": [
        "npx",
        "-y",
        "typescript-language-server",
        "--stdio"
      ],
      "extensions": [
        ".ts",
        ".tsx",
        ".js",
        ".jsx",
        ".mjs",
        ".cjs"
      ]
    },
    "json": {
      "command": [
        "npx",
        "-y",
        "vscode-json-languageserver",
        "--stdio"
      ],
      "extensions": [
        ".json",
        ".jsonc"
      ]
    },
    "yaml": {
      "command": [
        "npx",
        "-y",
        "yaml-language-server",
        "--stdio"
      ],
      "extensions": [
        ".yaml",
        ".yml"
      ]
    },
    "bash": {
      "command": [
        "npx",
        "-y",
        "bash-language-server",
        "start"
      ],
      "extensions": [
        ".sh",
        ".bash"
      ]
    },
    "go": {
      "command": [
        "C:/Users/anmarui74/go/bin/gopls.exe"
      ],
      "extensions": [
        ".go"
      ]
    },
    "rust": {
      "command": [
        "C:/Users/anmarui74/.cargo/bin/rust-analyzer.exe"
      ],
      "extensions": [
        ".rs"
      ]
    },
    "c": {
      "command": [
        "C:/Program Files/LLVM/bin/clangd.exe"
      ],
      "extensions": [
        ".c",
        ".h"
      ]
    },
    "cpp": {
      "command": [
        "C:/Program Files/LLVM/bin/clangd.exe"
      ],
      "extensions": [
        ".cpp",
        ".hpp",
        ".cc",
        ".cxx"
      ]
    },
    "markdown": {
      "command": [
        "C:/Users/anmarui74/AppData/Local/Programs/marksman/marksman.exe",
        "server"
      ],
      "extensions": [
        ".md",
        ".markdown"
      ]
    }
  },
  "agents": {
    "title": {
      "model": "local/qwen3.8-9b"
    },
    "nvidia": {
      "description": "Agente NVIDIA - NVIDIA Nemotron 3.5 Super VL 120B (A12B): tool calling nativo, gratis vía NIM. Predeterminado del agente nvidia desde el 24/10/2026 (antes Nemotron 3 Ultra 550B). Usable como primario (Shift+Tab) y como subagente delegado por DeepSeek",
      "mode": "all",
      "model": "nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b"
    },
    "multimodal": {
      "description": "Agente multimodal - MiMo-V2.6-Flash (OpenCode Go): omnimodal, contexto largo. Usable como primario (Shift+Tab) y como subagente delegado",
      "mode": "all",
      "model": "opencode-go/mimo-v2.6-flash",
      "system": "Eres un asistente multimodal experto. Analiza imágenes, screenshots y documentos junto con el texto. Para contextos largos, resume, extrae key points y responde con referencias precisas."
    }
  }
}
```

Los demás agentes, los proveedores y los permisos se **heredan** de la base (`opencode.jsonc`). El perfil local **redeclara** `nvidia` y `multimodal` para que sigan disponibles como subagentes cuando se abre con `ocv-local`.

---

## Perfil cloud

### Archivo: `C:\Users\anmarui74\.config\opencode\opencode-cloud.json`

Perfil para `ocv-cloud`. Bloquea los providers locales y desactiva el agente local, forzando todo a la nube.

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "shell": "powershell.exe",
  "default_agent": "cloud",
  "policies": [
    {
      "action": "provider.use",
      "resource": "lmstudio",
      "effect": "deny"
    },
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
    },
    "nvidia": {
      "description": "Agente NVIDIA - NVIDIA Nemotron 3.5 Super VL 120B (A12B): tool calling nativo, gratis vía NIM. Predeterminado del agente nvidia desde el 24/10/2026 (antes Nemotron 3 Ultra 550B). Usable como primario (Shift+Tab) y como subagente delegado por DeepSeek",
      "mode": "all",
      "model": "nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b"
    },
    "multimodal": {
      "description": "Agente multimodal - MiMo-V2.6-Flash (OpenCode Go): omnimodal, contexto largo. Usable como primario (Shift+Tab) y como subagente delegado",
      "mode": "all",
      "model": "opencode-go/mimo-v2.6-flash",
      "system": "Eres un asistente multimodal experto. Analiza imágenes, screenshots y documentos junto con el texto. Para contextos largos, resume, extrae key points y responde con referencias precisas."
    }
  },
  "lsp": {
    "python": {
      "command": [
        "npx",
        "-y",
        "basedpyright",
        "--stdio"
      ],
      "extensions": [
        ".py",
        ".pyw"
      ]
    },
    "typescript": {
      "command": [
        "npx",
        "-y",
        "typescript-language-server",
        "--stdio"
      ],
      "extensions": [
        ".ts",
        ".tsx",
        ".js",
        ".jsx",
        ".mjs",
        ".cjs"
      ]
    },
    "json": {
      "command": [
        "npx",
        "-y",
        "vscode-json-languageserver",
        "--stdio"
      ],
      "extensions": [
        ".json",
        ".jsonc"
      ]
    },
    "yaml": {
      "command": [
        "npx",
        "-y",
        "yaml-language-server",
        "--stdio"
      ],
      "extensions": [
        ".yaml",
        ".yml"
      ]
    },
    "bash": {
      "command": [
        "npx",
        "-y",
        "bash-language-server",
        "start"
      ],
      "extensions": [
        ".sh",
        ".bash"
      ]
    },
    "go": {
      "command": [
        "C:/Users/anmarui74/go/bin/gopls.exe"
      ],
      "extensions": [
        ".go"
      ]
    },
    "rust": {
      "command": [
        "C:/Users/anmarui74/.cargo/bin/rust-analyzer.exe"
      ],
      "extensions": [
        ".rs"
      ]
    },
    "c": {
      "command": [
        "C:/Program Files/LLVM/bin/clangd.exe"
      ],
      "extensions": [
        ".c",
        ".h"
      ]
    },
    "cpp": {
      "command": [
        "C:/Program Files/LLVM/bin/clangd.exe"
      ],
      "extensions": [
        ".cpp",
        ".hpp",
        ".cc",
        ".cxx"
      ]
    },
    "markdown": {
      "command": [
        "C:/Users/anmarui74/AppData/Local/Programs/marksman/marksman.exe",
        "server"
      ],
      "extensions": [
        ".md",
        ".markdown"
      ]
    }
  }
}
```

El resto (proveedores y MCPs) se hereda de la base **por la fusión que hace `Initialize-OcvProfileDir` en cada arranque** (V2 no hereda solo: el `opencode.jsonc` del perfil es la configuración completa). Los agentes `nvidia` y `multimodal` se redeclaran igual que en la base para seguir disponibles en modo cloud.

---

## Comparativa de perfiles

| Aspecto | `opencode.jsonc` (global) | `opencode-local.json` (local) | `opencode-cloud.json` (cloud) |
|---------|---------------------------|-------------------------------|-------------------------------|
| **Agente por defecto** | `cloud` | `local` | `cloud` |
| **Modelo raíz** | `opencode-go/deepseek-v4.1-flash` | `local/qwen3.8-9b` | (heredado) |
| **Agente local** | ✅ disponible | ✅ activo (primario) | ❌ desactivado |
| **Providers locales** | ✅ permitidos | ✅ permitidos | ❌ bloqueados (`policies`) |
| **context7** | ✅ | ❌ deshabilitado | ✅ (heredado) |
| **memory** | ✅ | ✅ | ✅ (heredado) |
| **LM Studio (VRAM)** | ❌ No carga | ✅ Carga modelo | ❌ No carga |

### ¿Cuándo usar cada perfil?

| Perfil | Cuándo usarlo |
|--------|---------------|
| **`ocv`** (global) | Uso general con todos los agentes y MCPs; base común. |
| **`ocv-local`** (local) | Trabajo offline/privado con LM Studio y MCPs esenciales (menos ruido de herramientas). |
| **`ocv-cloud`** (cloud) | Todo en la nube, sin arrancar LM Studio ni permitir providers locales. |

---

## Lanzadores (cambio entre perfiles)

Definidos en `C:\Users\anmarui74\OneDrive\Documentos\WindowsPowerShell\Microsoft.PowerShell_profile.ps1`. Los perfiles alternativos se cargan con `OPENCODE_CONFIG_DIR` + `--standalone`: **el JSON canónico nunca se copia encima de `opencode.jsonc`**; cada lanzador refresca su propio directorio en `~\.config\opencode-profiles\<perfil>\`.

```powershell
# LOCAL: arranca LM Studio + proxy + servidor TTS y abre OpenCode con opencode-local.json
ocv-local

# GLOBAL: arranca LM Studio + proxy + servidor TTS y abre con opencode.jsonc
ocv

# CLOUD: sin LM Studio; abre con opencode-cloud.json (providers locales bloqueados)
ocv-cloud

# Estado de LM Studio, modelo, proxy y servidor TTS
ocv-status
```

Patrón de las funciones:

```powershell
# Base: sin override, usa el directorio global ~\.config\opencode
function ocv {
    & "$global:OpenCodeConfigDir\start-lmstudio.ps1"
    Start-TtsServerIfNeeded
    if ($Rest) { opencode @Rest } else { opencode }
}

# Perfil alternativo: directorio propio + servidor privado (--standalone)
function ocv-local {
    & "$global:OpenCodeConfigDir\start-lmstudio.ps1"
    Start-TtsServerIfNeeded
    $dir = Initialize-OcvProfileDir -Name 'local'   # copia el JSON y crea junctions
    $prev = $env:OPENCODE_CONFIG_DIR
    $env:OPENCODE_CONFIG_DIR = $dir
    try { if ($Rest) { opencode --standalone @Rest } else { opencode --standalone } }
    finally {
        if ($null -eq $prev) { Remove-Item Env:OPENCODE_CONFIG_DIR -ErrorAction SilentlyContinue }
        else { $env:OPENCODE_CONFIG_DIR = $prev }
    }
}
```

`Initialize-OcvProfileDir` (función auxiliar del perfil) crea el directorio del perfil si falta, refresca `opencode.jsonc`, `tui.json`, `cli.json` y `AGENTS.md`, y crea las **junctions** a `plugins\`, `voice\`, `scripts\`, `prompts\`, `data\` y `node_modules\` del directorio global. Es idempotente: se ejecuta en cada arranque.

> 🧠 **Cambio de 2.5.0 (09/12/2026):** el servidor resuelve las instrucciones contra el **directorio de config activo**, que en los perfiles es `opencode-profiles\<perfil>`. Sin un `AGENTS.md` ahí, las reglas globales dejaban de cargarse. Por eso `Initialize-OcvProfileDir` copia ahora `AGENTS.md` a cada perfil (el original sigue en `~\.config\opencode\AGENTS.md`).

Comprobación del perfil realmente activo:

```powershell
# Directorio de config que usaría el proceso
opencode debug paths

# Config resuelta del perfil (agente por defecto, modelo, policies)
opencode --standalone debug config
```

- `ocv` y `ocv-local` arrancan **LM Studio** (puerto 1234) + el modelo `qwen3.8-9b` (contexto 80.000) + el **proxy** (puerto 4001).
- `ocv-cloud` **no** llama a `start-lmstudio.ps1`, así que nunca arranca el modelo local.
- Los tres llaman a `Start-TtsServerIfNeeded` (servidor TTS Kokoro, ver `03-configuracion-voz.md`).

> ⚠️ Los cambios de config requieren **reiniciar OpenCode** para surtir efecto.

> ⚠️ **No aplica en Windows:** en Linux la carga del modelo se controlaba con `start-opencode-server.sh` y `SKIP_LMSTUDIO=1`; en Windows simplemente se llama o no a `start-lmstudio.ps1`.

---

## Agentes

| Agente | Modelo | Modo | Descripción |
|--------|--------|------|-------------|
| `title` | `opencode-go/deepseek-v4.1-flash` | oculto | Genera títulos de sesión |
| `build` | `opencode-go/deepseek-v4.1-flash` | primary | Construcción de código |
| `plan` | `opencode-go/deepseek-v4.1-flash` | primary | Planificación |
| `local` | `local/qwen3.8-9b` | primary | Qwen 3.8 Q6_K en LM Studio (proxy 4001) |
| `cloud` | `opencode-go/deepseek-v4.1-flash` | primary | Predeterminado; delegación a subagentes permitida |
| `nvidia` | `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b` | all | NVIDIA Nemotron 3.5 Super VL 120B (A12B), tool calling nativo vía NIM |
| `multimodal` | `opencode-go/mimo-v2.6-flash` | all | MiMo-V2.6-Flash (OpenCode Go), omnimodal |

- `mode: "all"` → usable como **primario** (ciclo de agente) y como **subagente** delegado.
- Se cambia de agente primario con **Shift+Tab** (V2); `Ctrl+X` → `A` abre la lista.
- La configuración actual no declara `system` para `build`/`plan`; `prompts\read-agents.txt` existe en `prompts\` pero no está referenciado.

> 💡 **Nota V2:** el `model` de un agente primario no cambia el modelo de la sesión al seleccionarlo (la sesión guarda el suyo); sí se aplica cuando se usa como subagente.

---

## Proveedores

- **nvidia** — `https://integrate.api.nvidia.com/v1` · API key `nvapi-*` en `auth.json`. Whitelist manual de 9 modelos, todos operativos (ver más abajo).
- **local** — LM Studio a través del proxy `http://localhost:4001/v1` · paquete `@opencode/ai/providers/openai-compatible` · modelo `qwen3.8-9b`.

> 💡 En V2 el id `lmstudio` no resuelve (choca con el builtin); se usa un provider propio llamado `local`.

---

## Ranking y metodología NVIDIA

> **Criterio principal:** un modelo solo es útil en OpenCode si soporta **tool calling** y genera a una velocidad razonable. Se priorizó la velocidad.

**Metodología (verificación en vivo contra `https://integrate.api.nvidia.com/v1`):**

1. **Catálogo:** `GET /v1/models` — el catálogo `models.dev` de OpenCode está **desactualizado** para NVIDIA (lista modelos retirados).
2. **HTTP 200 real:** `POST /chat/completions` a cada candidato. Los listados sin endpoint de chat desplegado devuelven **404** → descartar.
3. **Velocidad:** generación real de ~180 tokens (no limitar a 5), exigir **≥ ~10 tok/s**.
4. **Tool calling (obligatorio):** petición con `tools: [get_current_time]` + `tool_choice: auto` y un **prompt imperativo** («usa la herramienta, no respondas de memoria»); exigir `tool_calls` reales. Un prompt genérico da falsos negativos.
5. **Reintentos:** los 429/500/503/timeout se reintentan con más margen antes de decidir.

**Whitelist actual (9 modelos, todos operativos; actualizado el 16/12/2026):**

| # | Modelo | tok/s | Tool calling | Estado |
|---|--------|-------|--------------|--------|
| 1 | `nvidia/nemotron-3.5-lightning-30b-a3b` | 118,9 | ✅ | ✅ HTTP 200 |
| 2 | `thinkingmachines/inkling-2-mini` | 118,3 | ✅ | ✅ HTTP 200 |
| 3 | `poolside/laguna-xs-2.1` | 108,4 | ✅ | ✅ HTTP 200 |
| 4 | `qwen/qwen4-35b-a3b` | 104,7 | ✅ | ✅ HTTP 200 |
| 5 | `nvidia/nemotron-3.5-super-vl-120b-a12b` (predeterminado) | 97,5 | ✅ | ✅ HTTP 200 |
| 6 | `nvidia/nemotron-3-nano-omni-30b-a3b-reasoning` | 82,2 | ✅ | ✅ HTTP 200 |
| 7 | `nvidia/nemotron-3-ultra-550b-a55b` | 42,1 | ✅ | ✅ HTTP 200 |
| 8 | `minimaxai/minimax-m3.1-flash` | 32,0 | ✅ | ✅ HTTP 200 |
| 9 | `stepfun-ai/step-5-preview` | 29,5 | ✅ | ✅ HTTP 200 |

> 🌟 **Añadidos el 13/12/2026** tras corregir el check automático: `thinkingmachines/inkling-2-mini`, `poolside/laguna-xs-2.1` y `stepfun-ai/step-5-preview`. Los tres figuraban como «HTTP 0» en la primera pasada por un bug de `Set-StrictMode` en el script (no por lentitud real) y al repetirlos pasaron la metodología completa.
>
> 🗑️ **Eliminados el 13/12/2026:** `meta/muse-glimmer-30b` (**410 Gone**, retirado) y `nvidia/nemotron-3.5-bolt-e4b` (**400**, sin endpoint de chat), que seguían declarados sin operar.
>
> 🗑️ **Actualización del 16/12/2026** (según la nota de `opencode-linux` en el buzón, verificada en Windows): retirado `mistralai/mistral-large-4-1t-a52b` (**HTTP 410 Gone**) y añadido `qwen/qwen4-35b-a3b` (104,7 tok/s en el check de Linux · 97,6 propia; tool calling y visión OK; contexto 1M). `qwen/qwen4-35b-a3b` y `thinkingmachines/inkling-2-mini` no están en `models.dev`, así que se declaran en `providers.nvidia.models` con metadata explícita (`modelID`, `name`, `capabilities` con tools/text+image y `limit` 1048576/32768). Windows mantiene su whitelist de 9 modelos operativos (no la reduce a los 6 de Linux ni reañade `nvidia/nemotron-3.5-bolt-e4b`, que sigue dando HTTP 400).
>
> ⏱️ Velocidades medidas generando 200 tokens; varían según la carga del servicio.

> ⏱️ Velocidades medidas el **13/12/2026** generando 200 tokens por modelo (misma metodología del script). Oscilan según la carga del servicio: la revisión del 24/10/2026 daba 77,3 / 50,7 / 49,5 / 41,8 / 35,6 / 26,8 / 20,0 tok/s sobre los mismos modelos.
>
> ⚠️ Los dos fueron eliminados de `providers.nvidia.models` de `opencode.jsonc` el 13/12/2026; el port PowerShell no los borra solo: informa y sugiere retirarlos (ver nota final de la sección).
>
> 🧠 `nvidia/nemotron-3-nano-omni-30b-a3b-reasoning` es de razonamiento: consume decenas de tokens en `reasoning_tokens` antes de llamar a la herramienta. Con `max_tokens` ≤150 da **falso negativo** de tool calling; con 800 devuelve `tool_calls` correctamente (verificado el 13/12/2026).

> 🗑️ Eliminados el 24/10/2026: `nvidia/nemotron-3-super-120b-a12b` (**HTTP 404**, fuera del catálogo), `meta/llama-3.2-11b-vision-instruct` (**4,2 tok/s**, por debajo del mínimo) y `openai/gpt-oss-20b` (**timeout >60 s**). 🌟 Añadidos el 24/10/2026: `nvidia/nemotron-3.5-super-vl-120b-a12b`, `minimaxai/minimax-m3.1-flash` y `nvidia/nemotron-3.5-bolt-e4b`. 🔴 Retirado antes: `minimaxai/minimax-m3` (**HTTP 410 Gone**, end of life el 09/09/2026; verificado el 10/10/2026).

> ⏱️ Descartados en la revisión del 24/10/2026 por lentitud o timeout: `z-ai/glm-5.3-flash` (0,2 tok/s), `google/gemma-4-31b-it` (0,1 tok/s), `stepfun-ai/step-5-preview` (29,3 tok/s pero ~52 s de arranque en frío), `deepseek-ai/deepseek-v4.1-flash`, `z-ai/glm-5.3`, `google/diffusiongemma-26b-a4b-it` y `meta/llama-3.2-90b-vision-instruct` (timeout ≥60 s). Con 404: `moonshotai/kimi-k2.6`, `nvidia/nemotron-nano-3-30b-a3b`, `nvidia/cosmos-reason2-8b`, `nvidia/llama-3.1-nemotron-ultra-253b-v1`.

> 🔎 El detalle del ranking (velocidades, descartados, retirados 410) está en la sección homónima del manual de Linux y en el grafo de memoria (entidad «Proveedor NVIDIA en OpenCode»).

> ⚠️ En Windows la verificación automática está registrada como **tarea programada** `OpenCode-Nvidia-Whitelist` (cada 2 semanas, martes 09:00) y ejecuta `scripts\check-nvidia-whitelist.ps1`. Ese port PowerShell **NO modifica los JSON**: informa y sugiere los 410/400 para borrarlos a mano (a diferencia del original de Linux). Resultado en `data\nvidia-whitelist.log`.

---

## MCPs

Configurados bajo `mcp.servers` (sintaxis V2). En Windows hay **2 MCPs**:

| MCP | Tipo | Comando / URL | Qué hace |
|-----|------|---------------|----------|
| **context7** | Remote | `https://mcp.context7.com/mcp` | Documentación técnica actualizada |
| **memory** | Local | `@modelcontextprotocol/server-memory` | Grafo de conocimiento persistente (`MEMORY_FILE_PATH`) |

- **Global y cloud:** los 2 activos.
- **Local:** `memory` activo; `context7` deshabilitado (`disabled: true`).

> 🔎 **Recorte del 02/12/2026:** se retiraron `filesystem`, `fetch` y `sequential_thinking`. La guía oficial de MCP advierte de que cada servidor consume contexto y arranque, y sus funciones ya las cubren las herramientas nativas: `filesystem` → `read`/`write`/`edit`/`glob`/`grep`; `fetch` → `webfetch`/`websearch`; `sequential_thinking` → el razonamiento del propio modelo. Además, `filesystem` escribía en todo el home sin pasar por las reglas `edit`.

---

## Permisos

```jsonc
"permissions": [
  { "action": "edit",  "resource": "*",         "effect": "ask" },
  { "action": "shell", "resource": "*",         "effect": "ask" },
  { "action": "shell", "resource": "sudo *",    "effect": "deny" },
  { "action": "shell", "resource": "pkexec *",  "effect": "deny" }
]
```

> ⚠️ **No aplica en Windows:** `sudo` y `pkexec` no existen; se conservan **denegados** por compatibilidad con el setup de Linux (antes `pkexec` estaba en `allow`, corregido el 02/12/2026). La elevación en Windows se hace por **UAC** (`Start-Process -Verb RunAs` o «Ejecutar como administrador»), que ya pasa por la regla genérica `shell * → ask`.

---

## LSP

> ✅ **OpenCode V2 2.5.1 sí ejecuta servidores LSP** a través del bloque `lsp` de la configuración.

Los tres perfiles (`opencode.jsonc`, `opencode-local.json`, `opencode-cloud.json`) declaran **10 servidores LSP**: cinco con `npx -y` (bajo demanda) y cinco con binario local instalado:

| Servidor | Comando | Extensiones |
|----------|---------|-------------|
| `python` | `npx -y basedpyright --stdio` | `.py`, `.pyw` |
| `typescript` | `npx -y typescript-language-server --stdio` | `.ts`, `.tsx`, `.js`, `.jsx`, `.mjs`, `.cjs` |
| `json` | `npx -y vscode-json-languageserver --stdio` | `.json`, `.jsonc` |
| `yaml` | `npx -y yaml-language-server --stdio` | `.yaml`, `.yml` |
| `bash` | `npx -y bash-language-server start` | `.sh`, `.bash` |
| `go` | `C:/Users/anmarui74/go/bin/gopls.exe` | `.go` |
| `rust` | `C:/Users/anmarui74/.cargo/bin/rust-analyzer.exe` | `.rs` |
| `c` | `C:/Program Files/LLVM/bin/clangd.exe` | `.c`, `.h` |
| `cpp` | `C:/Program Files/LLVM/bin/clangd.exe` | `.cpp`, `.hpp`, `.cc`, `.cxx` |
| `markdown` | `.../marksman/marksman.exe server` | `.md`, `.markdown` |

### Toolchains instalados (02/12/2026)

| Herramienta | Versión | Instalación | Ruta |
|---|---|---|---|
| Go | 1.27.4 | `winget GoLang.Go` (máquina, UAC) | `C:\Program Files\Go\bin\go.exe` |
| gopls | 0.24.0 | `go install golang.org/x/tools/gopls@latest` | `%USERPROFILE%\go\bin\gopls.exe` |
| LLVM / clangd | 23.1.7 | `winget LLVM.LLVM` (máquina, UAC) | `C:\Program Files\LLVM\bin\clangd.exe` |
| rustup / Rust | 1.29.3 / 1.100.1 | `winget Rustlang.Rustup` (usuario) | `%USERPROFILE%\.cargo\bin\` |
| rust-analyzer | 1.100.1 | `rustup component add rust-analyzer` | `%USERPROFILE%\.cargo\bin\rust-analyzer.exe` |
| marksman | 2026-02-08 | binario portable (GitHub) | `%LOCALAPPDATA%\Programs\marksman\marksman.exe` |

> 🔎 **Historial del 02/12/2026:** primero se retiraron `zsh`, `go`, `rust`, `c`, `cpp` y `markdown` porque sus paquetes npm no servían (`gopls` y `rust-analyzer` son *security holding packages* `0.0.1-security*`, `clangd` un stub de 391 bytes sin binario y `vscode-markdown-language-server` no existe) y el equipo no tenía los toolchains. Después se instalaron de verdad (tabla superior) y se reactivaron apuntando al binario. `zsh` sigue fuera: no existe en Windows.
>
> ⚠️ `clangd` y `go` se instalan a nivel de máquina con UAC; el paso **1b** de `instalar-opencode-win.ps1` los reproduce en una instalación desde cero.

> ⚠️ El servidor Python es **`basedpyright`** (paquete npm real). El nombre `@basedpyright/language-server` **no existe** y devuelve error 404 en npm.

> 🧪 Verificados: `basedpyright 1.40.1` y `typescript-language-server 6.0.0` arrancan correctamente. Los LSP corren en segundo plano y **no aparecen** en la barra lateral MiMo; se activan al abrir archivos de la extensión correspondiente.

---

## Dependencias npm

### Archivo: `C:\Users\anmarui74\.config\opencode\package.json`

```json
{
  "dependencies": {
    "@opencode/plugin": "^2.5.1",
    "@opencode/theme": "^2.5.1",
    "@opentui/core": "^0.9.17",
    "@opentui/solid": "^0.9.17",
    "solid-js": "^1.9.20"
  }
}
```

| Paquete | Versión | Propósito |
|---------|---------|-----------|
| `@opencode/plugin` | `^2.5.1` | SDK de plugins V2 (servidor y TUI) |
| `@opencode/theme` | `^2.5.1` | Tokens de tema para plugins TUI |
| `@opentui/core` | `^0.9.17` | Renderer OpenTUI (peer de TUI) |
| `@opentui/solid` | `^0.9.17` | Bindings Solid para OpenTUI |
| `solid-js` | `^1.9.20` | Reactividad de la UI de plugins TUI |

> ⚠️ **Imprescindible para la voz y la barra lateral.** `opencode-voice-modified/tui.js` y `plugins\antonio.sidebar-mimo\tui.tsx` importan `@opencode/plugin/tui`; si faltan estas dependencias el plugin no carga (falla en silencio) y la voz deja de funcionar. El instalador ejecuta `npm install` en la carpeta de config para restaurarlas.

> 📍 `@opencode-ai/plugin` (V1) no figura en el `package.json` actual y no lo usa ningún plugin; se puede desinstalar cuando npm lo permita sin conflictos de peers.

---

> 📁 `C:\Users\anmarui74\.config\opencode\opencode.jsonc` · `opencode-local.json` · `opencode-cloud.json` · `D:\Linux\Config\opencode-win\documentacion\04-perfiles-opencode-json.md`
