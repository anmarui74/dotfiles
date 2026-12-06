# ✅ Verificación de la configuración (07/11/2026)
Comprobación de que los manuales y la copia de seguridad coinciden con la configuración real de OpenCode en Windows

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Verificado · 0 desfases | 22/11/2026 · rev. 22/11/2026 | Antonio |

> Comprobación ejecutada durante el backup del 07/11/2026, automatizada con `check-documentacion.ps1` y `check-setup-completo.ps1`. Contrasta cada dato documentado con los archivos reales del sistema.

---

## 📑 Índice

1. [Resultado global](#resultado-global)
2. [Configuración real verificada](#configuración-real-verificada)
3. [Desfases corregidos](#desfases-corregidos)
4. [Flujo automatizado](#flujo-automatizado)
5. [Copia de seguridad](#copia-de-seguridad)
6. [Comandos usados](#comandos-usados)

---

## Resultado global

| Comprobación | Resultado |
|--------------|-----------|
| Sintaxis del instalador | ✅ OK |
| `PSScriptAnalyzer` del instalador | ✅ 0 errores |
| Estructura del respaldo (config, perfil, scripts, bin, documentacion, data) | ✅ Completa |
| Cobertura del instalador (ficheros activos desplegables) | ✅ 13 ficheros + 5 carpetas |
| Manuales vs configuración real (`check-documentacion.ps1`) | ✅ 0 desfases |
| Archivos activos vs respaldo (SHA256, 62 ficheros) | ✅ Idénticos |
| Espejo del vault de Obsidian | ✅ 0 desfases |
| Claves API en dotfiles y en `F:` | ✅ Ninguna |

---

## Configuración real verificada

| Elemento | Valor real (16/11/2026) |
|----------|-------------------------|
| OpenCode CLI (npm `@opencode/cli`) | **2.3.2** |
| App de escritorio | **2.3.2** (`%LOCALAPPDATA%\Programs\ai.opencode.desktop`) |
| Selección de perfil | `OPENCODE_CONFIG_DIR` + `--standalone` (`ocv-local` / `ocv-cloud`); `OPENCODE_CONFIG` ya no se usa |
| Modelo por defecto | `opencode-go/deepseek-v4.1-flash` (agente `cloud`) |
| Agente NVIDIA | `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b` |
| Agente multimodal | `opencode-go/mimo-v2.6-flash` |
| Whitelist NVIDIA | 7 modelos (rev. 24/10/2026) |
| Provider local | `local/qwen3.8-9b` vía proxy `http://localhost:4001/v1` · límite 81.920 / salida 8.192 |
| MCPs | 5 (`context7`, `filesystem`, `memory`, `fetch`, `sequential_thinking`) |
| LSP | 10 servidores (5 `npx -y` + 5 binarios: Go, Rust, C/C++, Markdown) |
| Compactación | `compaction.buffer: "40%"` · `tool_output`: 400 líneas / 8.192 B · `background_compaction: true` |
| Dependencias de plugins | `@opencode/plugin` ^2.1.4 · `@opencode/theme` ^2.1.4 · `@opentui/*` ^0.6.8 · `solid-js` ^1.9.12 |

---

## Desfases corregidos

| Documento | Desfase | Corrección |
|-----------|---------|------------|
| `README.md` (config activa) | `package.json` descrito como `@opencode-ai/plugin` · `mimo-v2.5` · «whitelist de 8» · `nemotron-3-super-120b` · LSP «2.0.26» | Dependencias reales · `mimo-v2.6-flash` · whitelist de 7 · `nemotron-3.5-super-vl-120b-a12b` · 2.2.6 |
| `README.md` (documentación) | Agentes sin id de modelo | Añadidos los ids reales de `nvidia` y `multimodal` |
| `02-configuracion-lmstudio.md` | Provider `lmstudio/...` · bloque V1 con `@ai-sdk/openai-compatible` · salida 32.000 · flujo `ocv` → `opencode-local.json` | Provider `local` · bloque `providers.local` real · salida 8.192 · `ocv` → `opencode.jsonc` (agente `cloud`) |
| `04-perfiles-opencode-json.md` | Faltaban `compaction` / `tool_output` / `background_compaction` · agentes de los perfiles local y cloud incompletos | Añadidos al perfil global, al local y al cloud |
| `05-configuracion-adicional.md` | `instructions` inexistente · tiempo solo wttr.in · hardware por `index.json` · «en Windows no se usa `.env`» · ruta de la tarea de backup | Carga automática · AEMET (+ wttr.in de respaldo) · CIM/`hardware-query.ps1` · `.env` real y desplegado · ruta `D:\...\scripts\backup-opencode.ps1` |
| `06-agents-md.md` | Estructura por rangos de línea · hardware `index.json` · tiempo solo wttr.in · timeline «solo Linux» · dashboard 4200 | Estructura real (36 apartados) · CIM · AEMET · `timeline-completo.ps1` · dashboard no implementado |
| `AGENTS.md` | Checklist decía «¿he usado wttr.in?» | «¿he usado AEMET (o wttr.in de respaldo)?» |

---

## Flujo automatizado

`scripts\backup-opencode.ps1` es ahora el **único comando** del backup: verifica el setup, verifica la documentación, copia el grafo y `auth.json`, sincroniza, espeja Obsidian, comprueba hash a hash, genera dotfiles saneados y publica en `F:`.

| Script | Función |
|--------|---------|
| `check-setup-completo.ps1` | Sintaxis, `PSScriptAnalyzer`, estructura, cobertura del instalador y (con `-CompararActivo`) hash activo/respaldo |
| `check-documentacion.ps1` | Deriva los datos reales de la config y exige que aparezcan en los manuales; registra los desfases en `data\documentacion-check.log` |
| `backup-opencode.ps1` | Orquestador del flujo completo |

> ⚠️ `check-documentacion.ps1` solo informa por defecto. Con `-EstrictoDocumentacion`, cualquier desfase **aborta** el backup. Con `-SinDocs` se omite la comprobación.

---

## Copia de seguridad

| Destino | Estado |
|---------|--------|
| `D:\Linux\Config\opencode-win\` | ✅ 64 archivos sincronizados · 62 idénticos a la config activa |
| `D:\Linux\Documentos\dotfiles\opencode-win` | ✅ Espejo saneado (sin claves) |
| `F:\@home\antonio\Config\opencode-win` | ✅ Publicado |
| `F:\@home\antonio\Documentos\dotfiles\opencode-win` | ✅ Publicado |
| Grafo de memoria | ✅ `mcp-memory-backup-20261107-183214.jsonl` + `memory.jsonl` |
| Credenciales (`auth.json`) | ✅ Copiadas a la raíz del respaldo |
| Vault de Obsidian | ✅ 0 desfases (incluye la nota de ajuste de contexto) |

---

## Comandos usados

```powershell
# Flujo completo (recomendado)
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\backup-opencode.ps1

# Solo verificar la documentación (no escribe)
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\check-documentacion.ps1

# Solo verificar el setup y el hash activo/respaldo
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\check-setup-completo.ps1 -CompararActivo

# Comprobar el espejo de Obsidian sin escribir
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\sync-obsidian.ps1 -Check
```

---

> 📁 `D:\Linux\Config\opencode-win\documentacion\verificacion-configuracion.md` · 🧠 `scripts\backup-opencode.ps1` · 🗂️ `C:\Users\anmarui74\MEGA\Obsidian\Obsidian\armarui74\OpenCode-win\`
