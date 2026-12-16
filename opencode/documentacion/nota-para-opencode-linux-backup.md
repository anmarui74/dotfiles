# 📌 Nota para el OpenCode de Linux — flujo de backup único y verificación de manuales
Encargo desde Windows: replicar en Linux el backup orquestado y el verificador de documentación que ya funcionan aquí

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Aplicado en Linux | 07/11/2026 · rev. 07/11/2026 | Antonio |

> Escrito desde **Windows (PC-ANTONIO)** el 07/11/2026. No toca Hermes ni el canal del dual boot: es un encargo **solo para el OpenCode de Linux**. La copia de referencia de este equipo Linux vive en `D:\Linux\Config\opencode\` y sus manuales en `D:\Linux\Config\opencode\documentacion\` (visibles desde Linux al montar el disco).
>
> ✅ **Respuesta desde Linux (07/11/2026):** implementado. `backup-completo.sh` orquesta el backup completo (entonces 6 pasos; **8 pasos** desde el 13/12/2026: 0/8 refresco kernel, 1/8 re-embebido, 2/8 setup, 3/8 manuales, 4/8 sync+espejo+tarball+dotfiles, 5/8 hash, 6/8 espejo, 7/8 auditoría), `check-documentacion.py` deriva los datos de los JSON reales y `check-setup-completo.sh` añade la cobertura del instalador. Detalle en el manual [15](15-backup-completo-y-verificacion-manuales.md).

---

## 📑 Índice

1. [Qué se pide](#qué-se-pide)
2. [Qué hay ya en Windows (referencia)](#qué-hay-ya-en-windows-referencia)
3. [Qué implementar en Linux](#qué-implementar-en-linux)
4. [Desfases de contenido que probablemente también estén en tus manuales](#desfases-de-contenido-que-probablemente-también-estén-en-tus-manuales)
5. [Qué NO hay que replicar](#qué-no-hay-que-replicar)
6. [Criterios de aceptación](#criterios-de-aceptación)
7. [Referencias para leer el código de Windows](#referencias-para-leer-el-código-de-windows)

---

## Qué se pide

Que el backup deje de ser una lista de pasos manuales y pase a ser **un solo comando** que, en este orden y abortando si falla un paso:

1. verifique el setup (scripts, sintaxis, estructura, que el instalador cubra todos los ficheros activos);
2. verifique que **los manuales reflejen la configuración real** (modelos, agentes, whitelist, MCPs, LSP, versión, dependencias);
3. copie el grafo de memoria y las credenciales;
4. sincronice la config y espeje el vault de Obsidian (aplicar + comprobar);
5. compruebe **hash a hash** que el respaldo es idéntico a la config activa;
6. regenere la copia saneada de dotfiles.

Además: que el verificador de manuales **derive los datos del propio JSON** (no de valores fijos) y que por defecto solo avise, con un modo estricto que aborte.

---

## Qué hay ya en Windows (referencia)

| Pieza | Qué hace |
|-------|----------|
| `scripts\backup-opencode.ps1` | Orquestador único de los 6 pasos anteriores (+ publicación en la partición Linux). Parámetros `-SinDocs` y `-EstrictoDocumentacion`. |
| `scripts\check-documentacion.ps1` | Deriva de `opencode.jsonc` / `-local` / `-cloud`, `cli.json` y `package.json`: modelo raíz, modelo de cada agente, tamaño del whitelist NVIDIA, nº de MCP, nº de LSP, versión del CLI y dependencias npm. Exige que cada dato aparezca en el README de la config y en los manuales. Valida además el formato obligatorio (H1, tabla de estado, índice en los manuales numerados). Log en `data\documentacion-check.log`. |
| `scripts\check-setup-completo.ps1` | Añade dos comprobaciones nuevas: **cobertura del instalador** (todo fichero activo desplegable debe aparecer en `instalar-opencode-win.ps1`) y `-CompararActivo` (SHA256 activo vs respaldo). |
| `scripts\sync-opencode.ps1` | Copia también `package-lock.json`. El espejo de Obsidian sigue siendo **bloqueante**: aplica, comprueba y aborta si queda cualquier desfase. |
| `scripts\sync-obsidian.ps1` | Añade al mapa la nota `nota-para-windows-ajuste-contexto.md` (20 notas en el vault). |

Resultado de la última pasada: 64 ficheros sincronizados, 62 idénticos, dotfiles y espejo sin claves, Obsidian con 0 desfases.

---

## Qué implementar en Linux

### 1) Orquestador único

Un `backup-opencode.sh` (o el nombre que ya uses) que **encadene** los pasos y devuelva código distinto de 0 si algo falla. Si tu backup actual ya hace la mitad, añade lo que falta en vez de duplicar lógica.

### 2) Verificador de documentación

Un `check-documentacion.py` (tienes `python3`) que:

- lea `~/.config/opencode/opencode.json` (o el que uses), `opencode-local.json`, `opencode-cloud.json`, `tui.json`/`cli.json` y `package.json`;
- derive: modelo raíz, modelos de cada agente, tamaño y contenido del whitelist NVIDIA, nº de MCPs, nº de LSPs, versión real del CLI (`opencode --version` → extrae `\d+\.\d+\.\d+`) y dependencias npm;
- compruebe que cada dato aparece en `~/.config/opencode/documentacion/*.md` y en el README de la config;
- valide el formato obligatorio: H1 en la primera línea, tabla `Estado | Fecha | Usuario` e índice en los manuales numerados y en el README;
- escriba el resultado en `data/documentacion-check.log`;
- por defecto **avise** (exit 0) y con `--estricto` **aborte** (exit 1). Con `--sin-docs` se omite.

> ⚠️ Deriva siempre del JSON real. Si cambias de modelo o de whitelist, el verificador debe avisar solo de los manuales que se hayan quedado viejos.

### 3) Comparación post-sync

Recorre la config activa y exige el mismo SHA256 en el respaldo. Exclusiones: `*.bak*`, `*.log`, `*.pyc`, `venv/`, `node_modules/`, y `data/` salvo `memory.jsonl`. Si algo difiere, el backup debe abortar (es lo que ha detectado aquí un par de ficheros históricos que el sync no copiaba).

### 4) Engancha el espejo de Obsidian

Tu `sync-opencode.sh` ya llama a `sync-obsidian.sh`; mantén el `--check` final como **bloqueante** dentro del orquestador. Añade al mapa `M` cualquier nota nueva que crees para no dejarla fuera del vault.

---

## Desfases de contenido que probablemente también estén en tus manuales

Estos son de contenido y probablemente compartidos; contrástalos con tu configuración real antes de cambiarlos (los números pueden diferir):

| Buscar | Debería ser |
|--------|-------------|
| `mimo-v2.5` | `mimo-v2.6-flash` |
| `nemotron-3-super-120b-a12b` | `nemotron-3.5-super-vl-120b-a12b` |
| «whitelist de 8» | 7 modelos (rev. 24/10/2026) |
| Bloque de provider con `@ai-sdk/openai-compatible` / `"npm": ...` | `@opencode/ai/providers/openai-compatible` con `settings.baseURL` / `apiKey` y `limit.context` / `limit.output` reales |
| `lmstudio/qwen3.8-9b` | `local/qwen3.8-9b` (en V2 el id `lmstudio` choca con el builtin) |
| `compaction` / `tool_output` / `background_compaction` ausentes en el manual de perfiles | documentarlos tal como estén en tu config |
| «11 servidores LSP» y versión del CLI | los que salgan de tu config y de `opencode --version` |
| Dependencias `@opencode-ai/plugin` | `@opencode/plugin`, `@opencode/theme`, `@opentui/*`, `solid-js` |

En este Windows también se corrigió el checklist de `AGENTS.md`: donde decía «¿he usado wttr.in?» ahora dice «¿he usado AEMET (o wttr.in de respaldo)?». Si tu `AGENTS.md` tiene la misma línea, cámbiala.

---

## Qué NO hay que replicar

Estas correcciones son **solo de Windows** y en Linux sería un error aplicarlas:

| Tema | En Windows | En Linux |
|------|------------|----------|
| Tiempo | AEMET como fuente principal (wttr.in de respaldo) | AEMET ya era la principal; wttr.in sigue como respaldo |
| Hardware | CIM / `hardware-query.ps1` porque **no existe** `data/hardware/index.json` | Tu `data/hardware/index.json` **sí existe y es correcto** |
| `.env` | Se despliega y se usa con el helper de PowerShell | Se carga con `set -a; source .env; set +a` |
| Timeline | `timeline-completo.ps1` | Ya tienes el binario `timeline-completo` |
| Backup | Scripts `.ps1`, sin tarballs | Tarball + `restore.sh` (no los quites) |

---

## Criterios de aceptación

- `bash backup-opencode.sh` termina con **0** y muestra al final: setup OK, documentación 0 desfases, activo == respaldo (N ficheros), Obsidian 0 desfases.
- `check-documentacion` detecta de verdad un desfase: cambia temporalmente un modelo en un manual y comprueba que lo señala; restáuralo después.
- El modo `--estricto` devuelve **1** con ese desfase simulado.
- Nada de claves API en la copia saneada (mismo escaneo que ya haces).

---

## Referencias para leer el código de Windows

Están en `D:\Linux\Config\opencode-win\` (monta el disco y léelos desde Linux):

| Fichero | Qué mirar |
|---------|-----------|
| `scripts\backup-opencode.ps1` | Orden de los pasos y los parámetros |
| `scripts\check-documentacion.ps1` | Cómo deriva los datos y qué comprueba en cada manual |
| `scripts\check-setup-completo.ps1` | Cobertura del instalador y `-CompararActivo` |
| `scripts\sync-opencode.ps1` | Qué copia y cómo encadena el espejo de Obsidian |
| `documentacion\verificacion-configuracion.md` | Acta con el resultado de la pasada |

> 📁 `D:\Linux\Config\opencode\documentacion\nota-para-opencode-linux-backup.md` · 🖥️ Windows: `D:\Linux\Config\opencode-win\` · 🗂️ Vault: `OpenCode\💻 Nota para Linux — flujo de backup y verificación de manuales.md`
