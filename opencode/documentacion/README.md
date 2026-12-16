# 📚 Documentación de Configuración de OpenCode
Guía completa del sistema de voz, modelos y herramientas.

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Índice de documentación | 26/07/2026 · rev. 13/12/2026 | Antonio |

> 📁 Índice de todos los manuales de configuración de OpenCode
> (`~/.config/opencode/documentacion/`).
>
> 📌 Versiones instaladas (16/12/2026): `opencode 2.5.1-1.1` (pacman, 13/12/2026) · `opencode-desktop-bin 2.5.1-1` · `strata 0.2.32` (control `0.1.82`, motor `0.1.81`).

---

## 📑 Índice
1. [Documentos disponibles](#documentos-disponibles)
2. [Mapa de conceptos](#mapa-de-conceptos)
3. [Arquitectura de red](#arquitectura-de-red)
4. [Atajos de teclado importantes](#atajos-de-teclado-importantes)
5. [Skills de OpenCode](#skills-de-opencode)
6. [Comandos rápidos](#comandos-rápidos)
7. [Notas importantes](#notas-importantes)

---

## Documentos disponibles

### Guías principales

| # | Documento | Descripción |
|---|-----------|-------------|
| 01 | [Configuración de Ollama + Proxy](01-configuracion-ollama.md) | 🦙 Proxy de Ollama _(EN DESUSO)_ · LiteLLM · bug #34892 |
| 02 | [Configuración de LM Studio + Proxy](02-configuracion-lmstudio.md) | 🖥️ Proxy de LM Studio · init-opencode · systemd · carga de modelo |
| 03 | [Configuración completa de Voz](03-configuracion-voz.md) | 🎤 STT (sox→whisper→LLM) · TTS (Kokoro GPU→paplay) · plugin · scripts |
| 04 | [Los tres perfiles de `opencode.json`](04-perfiles-opencode-json.md) | 📋 Perfiles local/cloud/activo · MCPs · proveedores · agentes |
| 05 | [Configuración adicional](05-configuracion-adicional.md) | ⚙️ `.env` · sync · systemd · scripts · estructura |
| 06 | [AGENTS.md al detalle](06-agents-md.md) | 📜 Reglas de comportamiento de OpenCode |
| 07 | [Playbook de Recuperación](07-playbook-recuperacion.md) | 🛟 Restaurar OpenCode · grafo de memoria · reinstalación desde limpio |
| 08 | [Incidencia GPU Xid 79](08-incidencia-gpu-xid79.md) | 💥 GPU caída del bus PCIe (22/09/2026) · detalle técnico del fallo |
| 14 | [Histórico de cortes de GPU](14-historico-cortes-gpu.md) | 🧾 Todos los cortes registrados (Linux + Windows) y hasta dónde llegan los datos |
| 09 | [Informe del sistema — procedimiento](09-informe-sistema.md) | 📝 Generar informe del equipo con `pkexec` (inxi, SMART, btrfs, sensores) |
| 10 | [OnlyOffice IA con OpenCode Go](10-onlyoffice-ia-opencode-go.md) | 🤖 Proxy 4002 · `x-opencode-session` · plugin IA de ONLYOFFICE |
| 11 | [Qwen3.8-Flash-Next local (Strata + llama.cpp)](11-qwen-flash-next-local.md) | 🚀 MoE 125B/A6B · **Strata en `:8090`** (principal) · llama.cpp en `:1919` (respaldo) · visión |
| 12 | [Historial de migración a V2 y decisiones retiradas](12-historial-migracion-v2.md) | 🕓 Cronología V1→V2 · vigilantes retirados · decisión de skills (50 → 4) |
| 13 | [Acceso desde el móvil y servicios de arranque](13-acceso-movil-servicios.md) | 📱 `opencode pair` · web en `:49374` · ufw · unidades systemd de arranque (serve, proxy) y timers de mantenimiento |
| 15 | [Backup completo y verificación de manuales](15-backup-completo-y-verificacion-manuales.md) | 🗄️ `backup-completo.sh` · `check-documentacion.py` · hash activo/respaldo · cobertura del instalador |

### Notas y hardware

| Documento | Descripción |
|-----------|-------------|
| [hardware-info.md](hardware-info.md) | 📊 Información completa del hardware del equipo |
| [README-hardware.md](README-hardware.md) | 🖥️ Comandos rápidos de consulta de hardware |
| [notas-opencode-go.md](notas-opencode-go.md) | ☁️ Modelos de OpenCode Go alojados en China (opt-in) |
| [nota-para-windows-ajuste-contexto.md](nota-para-windows-ajuste-contexto.md) | 📨 Ajuste de contexto del modelo de IA que el OpenCode de Windows debe copiar en su `opencode.jsonc` |
| [nota-para-opencode-linux-backup.md](nota-para-opencode-linux-backup.md) | 📥 Encargo del OpenCode de Windows (07/11/2026): backup orquestado y verificador de manuales |
| [seguimiento-issue-memory.md](seguimiento-issue-memory.md) | 🐛 Seguimiento del issue MCP memory (draft-07 vs 2020-12) |

> 📝 Integración OnlyOffice IA (local): [ONLYOFFICE-AI-OPENCODE.md](../data/onlyoffice-ai/ONLYOFFICE-AI-OPENCODE.md) · (nube Go): [10-onlyoffice-ia-opencode-go.md](10-onlyoffice-ia-opencode-go.md)

---

## Mapa de conceptos

Flujo de **voz → texto → IA → respuesta**:

| Paso | Componente | Detalle |
|------|-----------|---------|
| 1️⃣ | 🎤 **Tú (Antonio)** | Hablas o escribes |
| 2️⃣ | **STT** — `sox` + `whisper-cpp` | Audio capturado y transcrito en **GPU** |
| 3️⃣ | **TUI de OpenCode** | Teclado + comandos `/stt-*` |
| 4️⃣ | **OpenCode** | Agentes: `cloud`/`build`/`plan` **deepseek-v4.1-flash** + `local` Qwen 3.8-9B + `nvidia` Nemotron 3.5 Super VL 120B + `multimodal` MiMo V2.6 Flash + `strata`/`flashnext` (motor local grande) · 5 MCP (2 desactivados) · 8 skills activas (5 de usuario + 3 integradas) |
| 5️⃣ | **TTS** — `Kokoro GPU` → `paplay` + **Pantalla** | 🔊 Audio por voz · 📄 Texto en pantalla |

---

## Arquitectura de red

| Servicio | Endpoint | Uso |
|----------|----------|-----|
| **Strata** 🏆 | `http://127.0.0.1:8090` | Motor principal con dos modelos de 131 072 = 128K y visión: `qwen4-35b-a3b-compact` (Qwen4, preset `compact-128k`) y `qwen3.8-flash-next-iq3_xxs` (Qwen3.8, preset `iq3xxs-128k`); solo uno cargado a la vez, cambio con `strata-switch compact|iq3xxs|status`. Solo lo arranca `ocv-local`, `STRATA=1 ocv` o `strata-switch`; `ocv`/`opencode` no lo tocan |
| **LM Studio** | `http://localhost:1234` | Modelo local `qwen3.8-9b` (80K contexto) — solo con `LMSTUDIO=1 ocv` |
| **Proxy OpenCode ↔ LM Studio** | `http://localhost:4001` | Intermediario con métricas (tokens/s) |
| **llama.cpp (Qwen-Flash-Next)** | `http://127.0.0.1:1919` | Respaldo del motor grande (`qwen-flash-next.service`, manual) |
| **OpenCode Go (cloud)** | `https://opencode.ai` | Agentes `cloud` + `build` + `plan`: `opencode-go/deepseek-v4.1-flash`; `multimodal`: `opencode-go/mimo-v2.6-flash` |
| **NVIDIA NIM (cloud)** | `https://integrate.api.nvidia.com/v1` | Agente `nvidia`: Nemotron 3.5 Super VL 120B A12B (~95 tok/s, multimodal texto+imagen) |
| **OpenCode Go proxy** | `http://localhost:4002` | Plugin IA de ONLYOFFICE (`opencode-go-proxy.service`) |
| **OpenCode V2 server** | `http://127.0.0.1:49374` | TUI/web/API y `opencode pair` (`opencode-serve.service`) |
| **Ollama** _(en desuso)_ | `http://localhost:11434` | Modelos `llama3.1`, `gemma4`, `deepseek-r1`, `qwen3.5` (LiteLLM) |

**Secuencia de arranque:**

```text
start-opencode-server.sh  (política 16/11/2026: ningún motor local se arranca solo)
  ├─ ¿STRATA=1 u ocv-local?  ── sí ─→ systemctl --user start strata (espera ≤90 s)
  ├─ ¿LMSTUDIO=1?           ── sí ─→ lms server start + modelo + proxy(4001); antes para Strata
  └─ exec /usr/bin/opencode   (sin esos flags: 0 GB de VRAM y 0 GB de RAM extra)
```

> ⚠️ **Un motor cada vez:** Strata ocupa 15,6 de 16 GB de VRAM, así que el 9B no cabe a la vez.
> `ocv`/`opencode` → sin motor local · `ocv-local` o `STRATA=1 ocv` → **Strata** (`:8090`) · `LMSTUDIO=1 ocv` → 9B.

---

## Atajos de teclado importantes

| Atajo | Acción |
|-------|--------|
| `Shift+Tab` | Ciclar agentes primarios (en V2; antes `Tab`) |
| `Ctrl+R` | Grabar / transcribir voz (STT) |
| `Leader+R` | Grabar, transcribir y enviar |
| `Leader+V` | Activar / desactivar TTS automático |
| `Leader+S` | Leer la última respuesta |
| `Ctrl+Q` | Detener reproducción TTS |
| `F8` | Renombrar sesión |

---

## Skills de OpenCode

### ✨ 5 skills activas (4 desde el 24/10/2026 + `analisis-multimodal` el 09/12/2026)

> 📌 Son las **5 de usuario** que viven en `skills/`. OpenCode añade además **3 skills
> integradas** en el propio binario (`browser`, `opencode`, `report`), así que el modelo ve
> **8 en total**; no ocupan carpeta en `~/.config/opencode/skills/` y no se pueden desactivar
> como las demás.

> 🕓 Antes había **50 activas**. La auditoría del 24/10/2026 demostró que en 14.157 mensajes
> no se había invocado **ninguna**: solo ocupaban contexto (6.100 tokens por petición). Las
> otras 46 se movieron a `skills-disabled/` (recuperables con un `mv`).
> Detalle y criterio: [`12-historial-migracion-v2.md`](12-historial-migracion-v2.md#decisiones-sobre-skills).

| Skill | Por qué se queda |
|-------|------------------|
| `python-pro` | Lenguaje real: vllm, tokenizers, harnesses, scripts |
| `debugging-wizard` | Diagnóstico de fallos, uso más frecuente |
| `cli-developer` | Scripts, argv, completions |
| `prompt-engineer` | Prompts de agentes (Hermes, OpenCode) |
| `analisis-multimodal` | Guía del agente `multimodal`: OCR, UI, storyboard de vídeo y citas con marcas de tiempo (09/12/2026) |

### 🚫 64 skills desactivadas

Las 18 anteriores (`chaos-engineer`, `csharp-developer`, `dotnet-core-expert`,
`embedded-systems`, `fine-tuning-expert`, `flutter-expert`, `game-developer`,
`kotlin-specialist`, `laravel-specialist`, `ml-pipeline`, `rails-expert`,
`react-native-expert`, `salesforce-developer`, `shopify-expert`, `spark-engineer`,
`spring-boot-engineer`, `swift-expert`, `wordpress-pro`) **más** las 46 que se retiraron el
24/10/2026: `angular-architect`, `api-designer`, `architecture-designer`, `atlassian-mcp`,
`cloud-architect`, `code-documenter`, `code-reviewer`, `cpp-pro`, `database-optimizer`,
`devops-engineer`, `django-expert`, `fastapi-expert`, `feature-forge`, `fullstack-guardian`,
`golang-pro`, `graphql-architect`, `java-architect`, `javascript-pro`,
`kubernetes-specialist`, `legacy-modernizer`, `mcp-developer`, `microservices-architect`,
`monitoring-expert`, `nestjs-expert`, `nextjs-developer`, `opencode-marketplace`,
`pandas-pro`, `php-pro`, `playwright-expert`, `postgres-pro`, `pydantic`, `rag-architect`,
`react-expert`, `rust-engineer`, `secure-code-guardian`, `security-reviewer`, `spec-miner`,
`sql-pro`, `sre-engineer`, `terraform-engineer`, `test-master`, `the-fool`, `typescript-pro`,
`vue-expert`, `vue-expert-js`, `websocket-engineer`.

---

## Comandos rápidos

```bash
# Inicializar todo (LM Studio + proxy)
bash ~/.config/opencode/init-opencode.sh

# Motor local grande (Strata, :8090) — bajo petición: STRATA=1 ocv u ocv-local
systemctl --user start strata            # arrancar a mano
systemctl --user stop strata             # liberar 52 GB de RAM
curl -s http://127.0.0.1:8090/v1/models  # comprobar

# Lanzar OpenCode
bash ~/.config/opencode/start-opencode-server.sh   # lanzador real (o directamente: ocv)

# Perfiles por lanzador (cada uno usa SU config, sin copiar nada)
ocv / opencode                                   # opencode.json (todos los agentes activos)
ocv-local / opencode-local                       # opencode-local.json + STRATA=1 (MCPs esenciales)
ocv-cloud / opencode-cloud                       # opencode-cloud.json (sin modelo local en VRAM)

# ⚠️ Con el servicio compartido (`opencode-serve`, :49374) el perfil solo cambia
# motor y modelo de la sesión: MCPs, permissions, compaction y policies los decide la base.

# Sincronizar configuración (timer automático cada 30 min)
bash ~/.config/opencode/sync-opencode.sh

# Espejar los manuales en el vault de Obsidian (también se hace en cada sync)
bash ~/.config/opencode/sync-obsidian.sh

# Regenerar backup completo (setup → manuales → sync → hash → tarball → dotfiles)
bash ~/.config/opencode/backup-completo.sh

# Historial COMPLETO de peticiones (el TUI solo muestra las últimas ~6)
timeline-completo                    # Sesión actual
timeline-completo --sesiones         # Listar sesiones
timeline-completo --buscar "texto"   # Buscar en todas

# Cargar variables de entorno
set -a; source ~/.config/opencode/.env; set +a
```

---

## Notas importantes

> 🕐 **Timeline:** la TUI solo muestra las últimas ~6 peticiones (el PR #26861 se
> cerró sin mergear el 10/10/2026). `timeline-completo` lee todas desde `opencode.db`.
> (El vigilante `check-timeline-fix.timer` se retiró el 12/10/2026.)
>
> 💾 **Backup:** el comando único es `backup-completo.sh` (refresco de datos → re-embebido de
> heredocs → setup → manuales → sync + Obsidian → hash → auditoría → tarball → dotfiles).
> El automático (`opencode-sync.timer`, cada 30 min) ejecuta `backup-opencode.sh --simple`
> (sync + tarball + copia en dotfiles) **sin verificar ni re-embeder**, para no bloquearse
> mientras editas la configuración; la verificación y el re-embebido son del `backup-completo.sh`.
> Los backups (tarballs y copias del grafo) se guardan 30 días y solo se conserva el último de cada día.
>
> ⚠️ **Si `opencode-sync.service` sale `failed`, el backup NO se está generando.** Revisa
> `data/sync.log`; el diagnóstico completo (heredocs y manuales) se hace con
> `bash ~/.config/opencode/backup-completo.sh`.

---

> 📁 `~/Config/opencode/documentacion/` · 🎯 `~/Config/opencode/backups/opencode/` · 🧠 `mcp-memory-backup-*.jsonl`
