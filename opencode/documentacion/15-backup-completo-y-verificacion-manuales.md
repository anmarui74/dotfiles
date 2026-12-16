# 🗄️ Backup completo y verificación de manuales
Un solo comando que re-embebe heredocs, verifica setup y manuales, sincroniza, compara hash, espeja y empaqueta

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Activo | 07/11/2026 · rev. 13/12/2026 | Antonio |

> Nace del encargo del OpenCode de Windows (07/11/2026): replicar en Linux el backup
> orquestado y el verificador de documentación que ya funcionaban allí.

---

## 📑 Índice

1. [Comando único](#comando-único)
2. [Qué hace cada paso](#qué-hace-cada-paso)
3. [Verificador de manuales](#verificador-de-manuales)
4. [Comparación activo == respaldo](#comparación-activo--respaldo)
5. [Cobertura del instalador](#cobertura-del-instalador)
6. [Códigos de salida y opciones](#códigos-de-salida-y-opciones)
7. [Auditoría final](#auditoría-final)
8. [Qué NO cambia](#qué-no-cambia)

---

## Comando único

```bash
bash ~/.config/opencode/backup-completo.sh
```

Sustituye a la secuencia manual «backup + sync + espejo + comprobar». Si un paso
falla, aborta y **no** se queda con un backup a medias. El primer paso **refresca los
datos dinámicos** (kernel real en el manual de hardware, en el índice y en el heredoc
del instalador) para que el backup no dependa de que alguien se acuerde de hacerlo a
mano. El resultado se registra en `~/.config/opencode/data/backup-completo.log`.

| Pieza | Ruta |
|-------|------|
| Orquestador | `~/.config/opencode/backup-completo.sh` |
| Verificador de manuales | `~/.config/opencode/check-documentacion.py` |
| Verificación del setup | `~/.config/opencode/check-setup-completo.sh` |
| Empaquetado (lo sigue usando el orquestador) | `~/.config/opencode/backup-opencode.sh` |
| Registro | `~/.config/opencode/data/backup-completo.log` |

---

## Qué hace cada paso

| # | Paso | Quién lo ejecuta | Si falla |
|---|------|------------------|----------|
| 0 | **Refresco de datos dinámicos**: kernel real (`uname -r`) → `hardware-info.md`, índice de hardware y heredoc del instalador | Python embebido en `backup-completo.sh` | Aborta |
| 1 | **Re-embebido de los 59 heredocs del instalador** desde la config activa (`AGENTS.md`, `.env`, JSONs, scripts, plugins y unidades systemd). El mapa archivo→delimitador se lee de `check-setup-completo.sh`, así que una sola fuente de verdad | Python embebido en `backup-completo.sh` | Aborta; deja copia previa en `backups/setup-opencode-completo.sh.bak-reembed-*` |
| 2 | Verificación del setup (sintaxis, shellcheck, heredocs, estructura, comandos, antigüedad, cobertura) | `check-setup-completo.sh` | Aborta |
| 3 | Verificación de los manuales (datos derivados de los JSON + plantilla) | `check-documentacion.py` | Aborta solo con `--estricto`; si no, avisa y sigue (rc 2) |
| 4 | Sync a `~/Config/opencode/`, espejo de Obsidian, tarball y copia saneada en dotfiles | `sync-opencode.sh` → `backup-opencode.sh` | Aborta |
| 5 | Comparación SHA256 activo == respaldo | Python embebido | Aborta |
| 6 | Comprobación bloqueante del vault de Obsidian | `sync-obsidian.sh --check` | Aborta (avisa si el vault no está montado) |
| 7 | Auditoría final: estructura, secretos en dotfiles, tarball (600/700 y contenido), grafo y api-keys | Python embebido | Aborta si hay fallos; rc 2 si solo hay avisos |

> 💡 **Por qué el paso 1 va antes del 2 (13/12/2026):** el setup embebe copias de la
> configuración. Si se edita `AGENTS.md`, `.env` o un JSON y no se re-embebe, el paso 2
> aborta con «DIFIERE» —incluso con el mismo número de caracteres, porque compara
> contenido—. Re-embebiendo primero, el backup es idempotente y el instalador queda
> siempre fiel a la config activa. La copia de seguridad del setup se guarda en
> `~/Config/opencode/backups/` antes de escribir.

> 🔁 **Automático vs completo (13/12/2026):** `opencode-sync.timer` (cada 30 min) ejecuta
> `sync-opencode.sh` → `backup-opencode.sh --simple`: sincroniza, genera tarball y copia en
> dotfiles **sin verificar ni re-embeder**, para que el ciclo no se bloquee mientras editas la
> configuración. La secuencia completa con re-embebido, verificaciones y auditoría es
> `backup-completo.sh` (manual o cuando Antonio lo pida). Un `backup-opencode.sh` manual sin
> flag sí verifica antes de empaquetar.

> ⚠️ El paso 4/8 (sync) llama a `sync-opencode.sh`, que ya llamaba a `backup-opencode.sh`.
> Por eso el orquestador **no** se ha metido dentro de ninguno de los dos: se
> llamarían en bucle. La cadena es siempre `backup-completo.sh → sync → backup`.

---

## Verificador de manuales

`check-documentacion.py` **deriva los datos de la configuración real** (no de valores
fijos) y exige que aparezcan en los manuales:

| Dato | Origen | Dónde debe aparecer |
|------|--------|---------------------|
| Modelo raíz | `opencode.json` → `model` | `README.md` y manual 04 |
| Modelo de cada agente | `opencode.json` → `agents.*.model` | Manual 04 |
| Tamaño del whitelist NVIDIA | `providers.nvidia.whitelist` | `AGENTS.md` y manual 04 |
| Nº de servidores MCP | `mcp.servers` | `README.md` |
| LSP (V2 no los ejecuta) | `lsp` | `AGENTS.md` y manual 04 |
| Versión del CLI | `/usr/bin/opencode --version` | `README.md` y manual 12 |
| Dependencias npm | `package.json` (`{}`) | Manual 04 |
| Versión de Strata | `strata --version` | `README.md` y manual 11 |
| Kernel real | `uname -r` | `hardware-info.md` y `data/hardware/index.json` |
| Contexto de los modelos locales | `providers.*.models.*.limit.context` | Manual 04 (y Strata en `README.md`) |
| Frases obsoletas | lista interna (`auto-arrancado`, `(64K, visión)`, backup antiguo…) | `README.md` y manuales 04/05/11/13/15 |

También valida la **plantilla obligatoria** de los manuales numerados y del README:
H1 en la primera línea, tabla `| ⚙️ Estado | 📅 Fecha | 👤 Usuario |` e índice.

- **Por defecto avisa** (rc 0) y deja constancia en `data/documentacion-check.log`.
- Con **`--estricto`** sale con rc 1 si hay cualquier desfase.
- Con **`--sin-docs`** no comprueba nada.

Ejemplo de ejecución manual:

```bash
python3 ~/.config/opencode/check-documentacion.py --estricto
```

---

## Comparación activo == respaldo

Recorre la config activa y exige el **mismo SHA256** en su copia de
`~/Config/opencode/`:

- `AGENTS.md` → `~/Config/opencode/AGENTS.md`
- `documentacion/*.md` → `~/Config/opencode/documentacion/`
- `data/memory/memory.jsonl` → `~/Config/opencode/data/memory/`
- el resto → `~/Config/opencode/sesion-opencode/`

Se excluyen `*.bak*`, `*.log`, `*.pyc`, `*.tar.gz`, `package.json`,
`package-lock.json`, `service.json`, `setup-opencode-completo.sh`, los directorios
`backups/`, `sesion-opencode/`, `node_modules/`, `__pycache__/`, `models/`, `build/`,
`.git/` y todo `data/` salvo el grafo de memoria.

Si un fichero falta o difiere, el backup **aborta** y lista las rutas.

---

## Cobertura del instalador

`check-setup-completo.sh` añade una comprobación nueva (07/11/2026): todo fichero
desplegable de la config activa (scripts `*.sh`/`*.py`/`*.js`, JSON, `AGENTS.md`,
`.env`, plugins y los dos manuales que embebe el setup) debe aparecer en
`setup-opencode-completo.sh`. Así una instalación desde limpio no pierde un script
nuevo en silencio.

> 💡 Si editas un fichero embebido (`opencode.json`, `AGENTS.md`, `sync-obsidian.sh`,
> `check-setup-completo.sh`, `backup-completo.sh`, `check-documentacion.py`…), actualiza
> también su heredoc en el setup: `check-setup-completo.sh` te dirá cuál difiere y
> abortará el backup hasta que vuelvan a coincidir.

---

## Códigos de salida y opciones

| Código | Significado |
|--------|-------------|
| `0` | Todo correcto |
| `1` | Fallo: algún paso ha abortado |
| `2` | Terminado, pero con avisos (manuales desfasados sin `--estricto`, vault sin montar, api-keys sin actualizar) |

| Opción | Efecto |
|--------|--------|
| `--estricto` | Aborta si `check-documentacion.py` encuentra desfases |
| `--sin-docs` | Omite la verificación de manuales |
| `--sin-espejo` | Omite la comprobación del vault (útil si MEGA no está montado) |

---

## Auditoría final

El paso **7/8** vuelve a comprobar, sobre los artefactos ya generados, todo lo que
AGENTS.md exige. No se fía de que los pasos anteriores «hayan ido bien»:

| Comprobación | Qué se exige |
|--------------|--------------|
| Estructura | Sin `opencode*.json`/`cli.json` en la raíz de `~/Config/opencode/`; enlace simbólico del setup; manuales numerados solo en `documentacion/` |
| Secretos en dotfiles | Sin claves (`nvapi-`, `oc_sk_`, `sk-`, `AEMET_API_KEY=…`), sin `service.json`, `.env` ni `auth.json`; `.gitignore` con las 5 reglas |
| Setup saneado | La copia de dotfiles lleva `TU_CLAVE_AQUI` y no la clave real |
| Tarball | Permisos `600`, directorio `700`, y dentro `credenciales/auth.json`, `credenciales/api-keys-opencode.md`, `data/memory/memory.jsonl` y `restore.sh` |
| Grafo | Copia activa y estable, y **una sola** copia en dotfiles |
| api-keys | Todas las claves de `auth.json` y `.env` presentes en `~/Documentos/api-keys-opencode.md` |

- Un **fallo** de seguridad o de integridad **aborta** el backup (rc 1).
- Un **aviso** (por ejemplo, api-keys sin actualizar) termina con rc 2 para que se
  corrija antes de publicar, pero no rompe el backup.

---

## Qué NO cambia

- `backup-opencode.sh` sigue siendo el que genera el tarball y la copia saneada en
  dotfiles; el orquestador se apoya en él y después **audita** el resultado. También
  aplica la retención de 30 días (`LOG_RETENTION_DAYS`) y la **poda diaria** (último
  tarball y última copia del grafo de cada día).
- `sync-opencode.sh` y `sync-obsidian.sh` mantienen su funcionamiento y sus timers
  (cada 30 minutos y al guardar un manual).
- El `backup-opencode.sh` que se ejecuta cada 30 minutos por el timer **no** incluye
  la verificación de manuales: eso es solo del comando completo.

> 📁 `~/.config/opencode/backup-completo.sh` · `~/.config/opencode/check-documentacion.py` ·
> 🗂️ Vault: `OpenCode/💻 15 Backup completo y verificación de manuales.md`
