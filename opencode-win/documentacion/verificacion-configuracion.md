# ✅ Verificación de la configuración (16/12/2026)
Comprobación de que los manuales y la copia de seguridad coinciden con la configuración real de OpenCode en Windows

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Verificado · 0 desfases | 22/11/2026 · rev. 16/12/2026 | Antonio |

> Comprobación ejecutada durante el backup completo del 16/12/2026, automatizada con `check-documentacion.ps1`, `auditar-configuracion.ps1` y `check-setup-completo.ps1`. Contrasta cada dato documentado con los archivos reales del sistema, incluida la configuración resuelta del perfil que está en ejecución.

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
| Auditoría profunda (`auditar-configuracion.ps1`) | ✅ 65 comprobaciones · 0 desfases · 0 avisos |
| Perfil en ejecución vs base + cloud | ✅ 0 diferencias (fusión `Initialize-OcvProfileDir`) |
| Archivos activos vs respaldo (SHA256, 64 ficheros) | ✅ Idénticos |
| Espejo del vault de Obsidian | ✅ 0 desfases |
| Claves API en dotfiles y en `F:` | ✅ Ninguna |

---

## Configuración real verificada

| Elemento | Valor real (16/12/2026) |
|----------|-------------------------|
| OpenCode CLI (npm `@opencode/cli`) | **2.5.1** |
| App de escritorio | **2.5.1** (`%LOCALAPPDATA%\Programs\ai.opencode.desktop`) |
| Perfil en ejecución | `OPENCODE_CONFIG_DIR` = `C:\Users\anmarui74\.config\opencode-profiles\cloud`; `opencode debug paths` devuelve `config` = `...\cloud`. El `opencode.jsonc` del perfil es la fusión exacta de la base + `opencode-cloud.json` (0 diferencias) |
| Selección de perfil | `OPENCODE_CONFIG_DIR` + `--standalone` (`ocv-local` / `ocv-cloud`); `OPENCODE_CONFIG` ya no se usa |
| Modelo por defecto | `opencode-go/deepseek-v4.1-flash` (agente `cloud`) |
| Agente `title` | `opencode-go/deepseek-v4.1-flash` en base y cloud (`local/qwen3.8-9b` solo en el perfil local) |
| Agentes `build` / `plan` | `opencode-go/deepseek-v4.1-flash`, sin `system` declarado en la config actual |
| Agente NVIDIA | `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b` |
| Agente multimodal | `opencode-go/mimo-v2.6-flash` |
| Whitelist NVIDIA | 9 modelos, **todos operativos** (actualizado el 16/12/2026): retirado `mistral-large-4-1t-a52b` (410 Gone) y añadido `qwen/qwen4-35b-a3b` (104,7 tok/s; tool calling y visión OK); `qwen4` e `inkling-2-mini` declarados con metadata explícita; se mantienen los 8 operativos de la revisión del 13/12 y NO se reañade `nemotron-3.5-bolt-e4b` (400) |
| Perfil cloud | Agente `local` desactivado (`disabled: true`), `policies` deniegan `provider.use` de `lmstudio` y `local`, 2 MCPs y 10 LSP heredados de la base |
| Provider local | `local/qwen3.8-9b` vía proxy `http://localhost:4001/v1` · límite 80.000 / salida 8.192 |
| MCPs | 2 (`context7`, `memory`) bajo `mcp.servers` |
| LSP | 10 servidores (5 `npx -y` + 5 binarios: Go, Rust, C/C++, Markdown) |
| Permisos | `edit * ask`, `shell * ask`, `shell sudo * deny`, `shell pkexec * deny` |
| Compactación | `compaction.buffer: "20%"` · `keep.tokens: 15000` · `tool_output`: 1.500 líneas / 32.768 B · `compaction.background: true` |
| Dependencias de plugins | `@opencode/plugin` ^2.5.1 · `@opencode/theme` ^2.5.1 · `@opentui/*` ^0.9.17 · `solid-js` ^1.9.20 |
| Herramientas (16/12/2026) | Node v24.22.3 · npm 11.19.1 · Python 3.14.10 · Go 1.27.4 · gopls 0.24.0 · clangd 23.1.7 · Rust 1.100.1 · marksman 2026-02-08 · git 2.56.1 |

---

## Desfases corregidos

| Documento | Desfase | Corrección |
|-----------|---------|------------|
| `README.md` (config activa) | `package.json` descrito como `@opencode-ai/plugin` · `mimo-v2.5` · «whitelist de 8» · `nemotron-3-super-120b` · LSP «2.0.26» | Dependencias reales · `mimo-v2.6-flash` · whitelist de 9 · `nemotron-3.5-super-vl-120b-a12b` · 10 servidores LSP |
| `README.md` (documentación) | Agentes sin id de modelo | Añadidos los ids reales de `nvidia` y `multimodal` |
| `02-configuracion-lmstudio.md` | Provider `lmstudio/...` · bloque V1 con `@ai-sdk/openai-compatible` · salida 32.000 · flujo `ocv` → `opencode-local.json` | Provider `local` · bloque `providers.local` real · salida 8.192 · `ocv` → `opencode.jsonc` (agente `cloud`) |
| `04-perfiles-opencode-json.md` | Faltaban `compaction` / `tool_output` / `background_compaction` · agentes de los perfiles local y cloud incompletos | Añadidos al perfil global, al local y al cloud |
| `05-configuracion-adicional.md` | `instructions` inexistente · tiempo solo wttr.in · hardware por `index.json` · «en Windows no se usa `.env`» · ruta de la tarea de backup | Carga automática · AEMET (+ wttr.in de respaldo) · CIM/`hardware-query.ps1` · `.env` real y desplegado · ruta `D:\...\scripts\backup-completo.ps1` |
| `06-agents-md.md` | Estructura por rangos de línea · hardware `index.json` · tiempo solo wttr.in · timeline «solo Linux» · dashboard 4200 | Estructura real (36 apartados) · CIM · AEMET · `timeline-completo.ps1` · dashboard no implementado |
| `AGENTS.md` | Checklist decía «¿he usado wttr.in?» | «¿he usado AEMET (o wttr.in de respaldo)?» |
| `04-perfiles-opencode-json.md` · `05-configuracion-adicional.md` · `AGENTS.md` (13/12/2026) | Whitelist descrito como «7 modelos» con velocidades del 24/10 · faltaba `mistral-large-4-1t-a52b` · se decía que el script PowerShell elimina los 410 (no lo hace) · se daba la verificación automática por pendiente | 9 modelos declarados y 9 operativos (13/12/2026) · añadido `mistral-large-4-1t-a52b` y los 3 rescatados tras corregir `Set-StrictMode` · `muse-glimmer-30b` (410) y `nemotron-3.5-bolt-e4b` (400) marcados como caídos y luego eliminados · tarea `OpenCode-Nvidia-Whitelist` documentada |
| `verificacion-configuracion.md` (13/12/2026) | Tabla congelada en OpenCode 2.3.2 · 7 modelos · 5 MCPs · `buffer 40%` · `tool_output` 400/8.192 · límite 81.920 · dependencias ^2.1.4 | 2.5.1 · 9/9 modelos · 2 MCPs · `buffer 20%` + `keep.tokens 15000` · 1.500/32.768 · 80.000 · ^2.5.1 / ^0.9.17 / ^1.9.20 + versiones de herramientas |
| `04-perfiles-opencode-json.md` (16/12/2026) | Bloque JSON del perfil global no coincidía con `opencode.jsonc` (`pkexec` como `allow`, `title` en `local/qwen3.8-9b`, `system` de `build`/`plan` a `read-agents.txt` inexistente en la config, descripciones/system abreviados, sin `timezone`/`update`/`watcher`) · bloques local/cloud sin las descripciones reales · tabla de agentes con `title`/`read-agents` desfasados · aviso obsoleto de los 2 modelos eliminados · dependencias `^2.1.4`/`^0.6.8`/`^1.9.12` | Bloques JSON sustituidos por el contenido exacto de `opencode.jsonc`, `opencode-local.json` y `opencode-cloud.json` · tabla de agentes y nota de `read-agents.txt` corregidas · aviso actualizado · `package.json` y tabla a `^2.5.1` / `^0.9.17` / `^1.9.20` |
| `README.md` documentación y README activo (16/12/2026) | `5 MCP` en el mapa de conceptos · descripción de `prompts\read-agents.txt` como usado por `build`/`plan` · `title` en `local/qwen3.8-9b` | 2 MCP · prompt de apoyo no referenciado por la config actual · `title` = `opencode-go/deepseek-v4.1-flash` |

---

## Flujo automatizado

`scripts\backup-completo.ps1` es el **orquestador del backup completo** (6 fases, con lock y log persistente): verifica el setup, verifica los manuales (cadenas + auditoría profunda), delega en `backup-opencode.ps1 -SinDocs` el sync + grafo + `auth.json` + dotfiles + `F:`, compara SHA256 activo/respaldo, comprueba de forma bloqueante el espejo de Obsidian y hace la auditoría final. La tarea programada `OpenCode-Backup` lo ejecuta con `-EstrictoDocumentacion`.

| Script | Función |
|--------|---------|
| `check-setup-completo.ps1` | Sintaxis, `PSScriptAnalyzer`, estructura, cobertura del instalador y (con `-CompararActivo`) hash activo/respaldo |
| `check-documentacion.ps1` | Deriva los datos reales de la config y exige que aparezcan en los manuales; registra los desfases en `data\documentacion-check.log` |
| `auditar-configuracion.ps1` | Auditoría profunda (65 comprobaciones): versiones reales de herramientas, TODOS los modelos NVIDIA declarados, bloque JSON literal del manual 04, límites, compactación, `tool_output` y estado de las tareas programadas |
| `backup-completo.ps1` | Orquestador del backup completo (6 fases) |
| `backup-opencode.ps1` | Sync de configuración, grafo de memoria, `auth.json`, dotfiles y espejo en `F:` (lo invoca el orquestador con `-SinDocs`) |

> ℹ️ `check-documentacion.ps1` solo informa por defecto. Con `-EstrictoDocumentacion` (o con `-Estricto` en el propio checker), cualquier desfase **aborta** el backup. Con `-SinDocs` se omite la comprobación. Cualquier desfase en la auditoría profunda también aborta en modo estricto.

---

## Copia de seguridad

| Destino | Estado |
|---------|--------|
| `D:\Linux\Config\opencode-win\` | ✅ 64 archivos sincronizados · 64 idénticos a la config activa (SHA256) |
| `D:\Linux\Documentos\dotfiles\opencode-win` | ✅ Espejo saneado (sin claves) |
| `F:\@home\antonio\Config\opencode-win` | ✅ Publicado |
| `F:\@home\antonio\Documentos\dotfiles\opencode-win` | ✅ Publicado |
| Grafo de memoria | ✅ Copia con fecha `mcp-memory-backup-20261216-*.jsonl` + `memory.jsonl` (deduplicadas por contenido) |
| Credenciales (`auth.json`) | ✅ Copiadas a la raíz del respaldo |
| Vault de Obsidian | ✅ 0 desfases (incluye los manuales actualizados y la nota de ajuste de contexto) |

---

## Comandos usados

```powershell
# Flujo completo en modo estricto (lo mismo que la tarea OpenCode-Backup)
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\backup-completo.ps1 -EstrictoDocumentacion

# Solo verificar la documentación (no escribe)
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\check-documentacion.ps1

# Solo auditoría profunda de manuales vs configuración real
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\auditar-configuracion.ps1

# Solo verificar el setup y el hash activo/respaldo
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\check-setup-completo.ps1 -CompararActivo

# Comprobar el espejo de Obsidian sin escribir
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\sync-obsidian.ps1 -Check
```

---

> 📁 `D:\Linux\Config\opencode-win\documentacion\verificacion-configuracion.md` · ⚙️ `scripts\backup-completo.ps1` · 🗂️ `C:\Users\anmarui74\MEGA\Obsidian\armarui74\OpenCode-win\`
