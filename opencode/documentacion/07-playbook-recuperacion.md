# 🛟 Playbook de Recuperación de OpenCode

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| 🛟 Recuperación | 05/09/2026 · rev. 08/12/2026 | Antonio |

> Procedimiento paso a paso para restaurar OpenCode desde un backup o una
> reinstalación desde limpio, recuperar el grafo de memoria y re-sincronizar
> todo el sistema.

---

## 📑 Índice

1. [Antes de empezar](#antes-de-empezar)
2. [Escenario A: restaurar el grafo de memoria (pérdida/corrupción)](#escenario-a-restaurar-el-grafo-de-memoria)
3. [Escenario B: reinstalación desde limpio (tarball de backup)](#escenario-b-reinstalación-desde-limpio)
4. [Escenario C: recuperar solo un archivo de configuración](#escenario-c-recuperar-solo-un-archivo)
5. [Re-sincronización y verificación](#re-sincronización-y-verificación)
6. [Checklist de verificación final](#checklist-de-verificación-final)
7. [Soluciones a problemas comunes](#soluciones-a-problemas-comunes)

---

## Antes de empezar

### 🔑 Rutas clave

| Elemento | Ruta |
|----------|------|
| Config activa | `~/.config/opencode/` |
| Copia de seguridad | `~/Config/opencode/` |
| Tarballs de backup | `~/Config/opencode/backups/opencode/opencode-backup-*.tar.gz` |
| Grafo de memoria (activo) | `~/.config/opencode/data/memory/memory.jsonl` |
| Grafo de memoria (copia estable → dotfiles) | `~/Config/opencode/data/memory/memory.jsonl` |
| Grafo de memoria (histórico local, NO va a dotfiles) | `~/Config/opencode/backups/mcp-memory-backup-*.jsonl` |
| Variables de entorno | `~/.config/opencode/.env` |
| Credenciales de proveedores LLM (NVIDIA, OpenCode GO) | `~/.local/share/opencode/auth.json` (backup en `credenciales/auth.json` del tarball) |
| Listado de API keys de Antonio | `~/Documentos/api-keys-opencode.md` (backup en `credenciales/api-keys-opencode.md` del tarball) |
| Base de datos de sesiones | `~/.local/share/opencode/opencode.db` |
| Cache de plugins npm | `~/.config/opencode/node_modules/` (en V2 las dependencias del plugin viven aquí; `~/.cache/opencode/` solo guarda `bin/`) |

### ⏸️ Detener servicios antes de restaurar

```bash
systemctl --user stop opencode-sync.timer 2>/dev/null
pkill -f "lmstudio-proxy" 2>/dev/null
pkill -f "opencode" 2>/dev/null
```

> ⚠️ Detener el timer evita que el sync automático (cada 30 min) interfiera
> mientras restauras archivos. Al terminar, vuelve a arrancarlo.

### 🔐 Claves y permisos (rev. 22/09/2026)

| Regla | Detalle |
|-------|---------|
| **Las claves SÍ van en `~/Config/opencode/`** | Dentro de los tarballs (`credenciales/auth.json`). También el **instalador las embebe** (`.env` saneado solo en dotfiles) |
| **Las claves NUNCA van en `~/Documentos/dotfiles/`** | Esa es la frontera real |
| **Permisos `600`/`700`** | El tarball se crea con `umask 077` + `chmod 600` y su directorio con `chmod 700` (contiene `auth.json` en claro). Antes quedaban en `644`/`755` |
| **Dotfiles con `--delete-excluded`** | Con solo `--delete`, lo que está en la lista de exclusión **no se purga** del destino |
| **Grafo de memoria** | **No se excluye** de dotfiles, pero va en **UNA sola copia** (`data/memory/memory.jsonl`). Las 179 copias fechadas de `backups/` se dejaron de versionar |
| **`backups/` excluido** | Se excluye **todo** el directorio `backups/` del volcado a dotfiles (desde el 22/09/2026), no solo `backups/opencode/` |
| **Logs excluidos** | El tarball **no** incluye `data/*.log` (logs de ejecución volátiles); la copia de dotfiles tampoco (rev. 11/10/2026) |
| **Saneado del instalador** | En dotfiles se sustituyen las claves por `TU_CLAVE_AQUI`. **Nunca** sanear el canónico de `sesion-opencode/` |

Verificar antes de commitear:

```bash
cd ~/Documentos/dotfiles
git grep -nIP '(nvapi-|oc_sk_)[A-Za-z0-9_-]{15,}|(^|[^A-Za-z0-9])sk-[A-Za-z0-9]{25,}|AEMET_API_KEY=[A-Za-z0-9]{15,}' -- ':(exclude)*.md'
```

---

## Escenario A: restaurar el grafo de memoria

Para cuando el grafo se pierde o corrompe (el servidor MCP memory no carga,
errores de entidades vacías, archivo dañado, etc.).

### Paso 1 — Localizar el backup más reciente

```bash
ls -t ~/Config/opencode/backups/mcp-memory-backup-*.jsonl | head -1
```

Guarda la ruta resultante, por ejemplo:
`/home/antonio/Config/opencode/backups/mcp-memory-backup-20261011-111242.jsonl`

### Paso 2 — Hacer copia del grafo actual (por seguridad)

```bash
cp ~/.config/opencode/data/memory/memory.jsonl ~/.config/opencode/data/memory/memory.jsonl.corrupto 2>/dev/null
```

### Paso 3 — Copiar el backup a la ruta activa

```bash
cp /home/antonio/Config/opencode/backups/mcp-memory-backup-XXXX.jsonl \
   ~/.config/opencode/data/memory/memory.jsonl
```

### Paso 4 — Verificar que el archivo es JSONL válido

```bash
python3 -c "import json; [json.loads(l) for l in open('/home/antonio/.config/opencode/data/memory/memory.jsonl') if l.strip()]; print('✅ grafo OK')"
```

### Paso 5 — Reiniciar OpenCode

El servidor MCP memory lee `MEMORY_FILE_PATH` (vía `environment` en el bloque
`mcp.memory` de `opencode.json`; los perfiles lo heredan). Al abrir `opencode`/`ocv` se recarga el
grafo automáticamente.

---

## Escenario B: reinstalación desde limpio

Para cuando reinstalas el sistema o OpenCode desde cero.

### Paso 1 — Localizar el tarball más reciente

```bash
ls -t ~/Config/opencode/backups/opencode/opencode-backup-*.tar.gz | head -1
```

### Paso 2 — Instalar OpenCode y dependencias base

```bash
# OpenCode (CachyOS/Arch)
pkexec pacman -S opencode

# Herramientas de lint/LSP (V2 no ejecuta LSP; sirven por terminal)
pkexec pacman -S --needed shellcheck shfmt marksman clang
```

### Paso 3 — Ejecutar el instalador completo desde el tarball

Extrae el tarball y ejecuta el `setup-opencode-completo.sh` que contiene:

```bash
mkdir -p /tmp/opencode-restore
tar xzf ~/Config/opencode/backups/opencode/opencode-backup-XXXX.tar.gz -C /tmp/opencode-restore
ls /tmp/opencode-restore   # debe contener setup-opencode-completo.sh + restore.sh
```

> 📌 El instalador `setup-opencode-completo.sh` (con todos los heredocs
> embebidos) reinstala configuración, scripts, perfiles, skills, voz y MCPs.
> El `restore.sh` coloca el setup en `~/Config/opencode/sesion-opencode/`.

> 📄 También restaura `~/Documentos/api-keys-opencode.md` (permisos `600`) desde
> `credenciales/api-keys-opencode.md`: ese listado vive fuera de la config, así que
> sin este paso se perdía al reinstalar.
>
> 🔑 El `restore.sh` restaura también `auth.json` (credenciales de NVIDIA
> `nvapi-*` y OpenCode GO `sk-*`) a `~/.local/share/opencode/auth.json`
> desde `credenciales/auth.json` del tarball. Sin este paso, los agentes
> en la nube no funcionan tras reinstalar.

Ejecuta el instalador:

```bash
bash /tmp/opencode-restore/setup-opencode-completo.sh
```

> ⚠️ Si aparece una ventana de `pkexec`, introduce tu contraseña (el script la
> usa para instalar paquetes con privilegios).

### Paso 4 — Restaurar el grafo de memoria

Siguiendo el [Escenario A](#escenario-a-restaurar-el-grafo-de-memoria), copia
el backup del grafo a la ruta activa.

### Paso 5 — Base de datos de sesiones (NO incluida en el tarball)

⚠️ El tarball de backup **no incluye** `~/.local/share/opencode/opencode.db`: cubre
`~/.config/opencode/`, más `auth.json` (credenciales) y el grafo de memoria. Para no perder
el historial de sesiones/peticiones, haz una copia aparte **antes** de reinstalar:

```bash
cp ~/.local/share/opencode/opencode.db ~/Config/opencode/backups/opencode.db.$(date +%Y%m%d)
```

Y al reinstalar, restáurala en su sitio:

```bash
cp ~/Config/opencode/backups/opencode.db.XXXXXXXX ~/.local/share/opencode/opencode.db
```

> Este paso recupera el historial de sesiones y peticiones (TUI timeline, `timeline-completo`).

### Paso 6 — Re-sincronizar y verificar

Sigue la sección [Re-sincronización](#re-sincronización-y-verificación).

---

## Escenario C: recuperar solo un archivo

Para cuando solo necesitas un fichero concreto (un JSON, script o doc).

### Paso 1 — Extraer el archivo del tarball

```bash
tar xzf ~/Config/opencode/backups/opencode/opencode-backup-XXXX.tar.gz \
  -C /tmp/opencode-restore ./opencode.json
```

### Paso 2 — Copiar a la ruta activa

```bash
cp /tmp/opencode-restore/opencode.json ~/.config/opencode/opencode.json
```

> 📌 Dentro del tarball los archivos van en la **raíz** (`./opencode.json`, `./AGENTS.md`, `./cli.json`, `./documentacion/…`), **no** bajo `.config/opencode/`.

### Paso 3 — Re-sincronizar a Config/opencode

```bash
bash ~/.config/opencode/sync-opencode.sh
```

---

## Re-sincronización y verificación

Tras cualquier restauración, ejecuta en orden:

```bash
# 1. Cargar variables de entorno
set -a; source ~/.config/opencode/.env; set +a

# 2. Componentes: comprobar sin arrancar motores (16/12/2026)
#    ⚠️ init-opencode.sh sigue arrancando LM Studio y cargando el modelo 9B, lo que
#    contradice la política de no arrancar motores por defecto. Solo lanzarlo si se
#    quiere levantar LM Studio a propósito; para verificar, mejor:
wc -l ~/.config/opencode/data/memory/memory.jsonl      # grafo de memoria
systemctl --user is-active opencode-serve opencode-go-proxy   # servicios
# Motores locales: arrancar a mano con `strata-switch` (Strata) o `LMSTUDIO=1 ocv` (9B)

# 3. Arrancar el timer de sync de nuevo
systemctl --user start opencode-sync.timer

# 4. Regenerar el backup completo (setup → manuales → sync → hash → tarball → dotfiles)
bash ~/.config/opencode/backup-completo.sh
```

---

## Checklist de verificación final

| # | Comprobación | Comando |
|---|--------------|---------|
| 1 | Strata en 8090 (**apagado por defecto**; se arranca con `strata-switch compact\|iq3xxs`) | `strata-switch status` · `curl -s http://127.0.0.1:8090/v1/models | head` |
| 1b | LM Studio en 1234 (**solo si** se ha pedido con `LMSTUDIO=1 ocv`) | `curl -s http://localhost:1234/v1/models | head` |
| 2 | Proxy del 9B en 4001 (solo con LM Studio levantado) | `curl -s http://localhost:4001/v1/models | head` |
| 3 | Dashboard de métricas en 4200 | `curl -s http://localhost:4200/api/metrics` |
| 4 | Grafo de memoria cargado | `wc -l ~/.config/opencode/data/memory/memory.jsonl` |
| 5 | PWAs en el Escritorio | `ls /home/antonio/Escritorio/chrome-*.desktop` |
| 6 | Timer de sync activo | `systemctl --user status opencode-sync.timer` |
| 7 | Variables de entorno | `echo $MEMORY_FILE_PATH` |
| 8 | Historial de sesiones | `timeline-completo --sesiones` |
| 9 | Plugin TUI de voz + sidebar-mimo | abrir `opencode` y verificar barra lateral |

---

## Soluciones a problemas comunes

| Problema | Causa probable | Solución |
|----------|----------------|----------|
| MCP memory no carga sus herramientas | Issue #39908 (draft-07 vs 2020-12) | Ver seguimiento-issue-memory.md; usar el grafo desde backups |
| Error `-32602` al añadir observaciones | Falta `entityName` en el array | Revisar AGENTS.md → Recordatorio MCP memory |
| El proxy no responde en 4001 | Proceso no arrancado | `bash ~/.config/opencode/start-lmstudio-server.sh` |
| El dashboard no muestra datos | `ENABLE_METRICS=false` o proxy viejo | Verificar `.env` y que `lmstudio-proxy.py` sea la versión con métricas |
| TUI no muestra historial completo | Límite hardcodeado (~6 peticiones, PR #26861) | Usar `timeline-completo` |
| Modelo de OpenCode Go requiere opt-in | Migración a hosting en China | Activar toggle en https://opencode.ai/workspace/wrk_01KWNJZHA9QS258DM0M2KY8PNZ/go |
| `/mnt/seagate` no monta y `hermes-renumerar` falla cada minuto | El volumen NTFS está «scheduled for check» (`volume is dirty`): el montaje del arranque falla en bucle hasta `start-limit-hit` y el automount queda muerto | Reparación rápida desde Linux: `ntfsfix` + `ntfsfix -d` + `reset-failed` del `.mount` + reinicio del `.automount` (ver el caso del 08/12/2026). Reparación definitiva: `chkdsk /f` desde Windows con Linux apagado. ✅ **Resuelto el 25/10/2026:** `Volume Flags = 0x0000`, `force` retirado del fstab y monta limpio. El servicio lleva `ExecCondition`: si el disco no está, queda *skipped* en vez de *failed* |

---

> 📌 **Caso real (25/10/2026, cerrado):** el Seagate dejó de montar tras una corrupción de `$MFT`
> (`$MFTMirr does not match $MFT (record 3)`) y quedó marcado `VOLUME_MUST_CHECK`. SMART del
> disco: ✅ PASSED (hardware sano). `ntfsfix` corrigió la MFT y se añadió `force` al `fstab` como
> parche; Antonio ejecutó el `chkdsk /f` en Windows y el **25/10 a las 13:16** se verificó
> `Volume Flags = 0x0000`, se retiró `force` y el disco monta y escribe con normalidad.
> El timer `hermes-renumerar.timer` (cada minuto) dependía del disco y marcaba `failed` en cada
> pasada: ahora `ExecCondition` lo salta limpiamente.

---

> 📌 **Caso real (08/12/2026, mismo síntoma):** tras un apagado forzoso por fallo de la GPU,
> `mnt-seagate.mount` volvió a fallar en bucle (`ntfs3(sdd1): volume is dirty and "force" flag
> is not set`). Reparado **sin** añadir `force` al `fstab`:
>
> ```bash
> export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/1000/bus"
> export XDG_RUNTIME_DIR="/run/user/1000"
> pkexec ntfsfix /dev/sdd1          # corrige $MFTMirr y vacía el journal
> pkexec ntfsfix -d /dev/sdd1       # limpia el flag dirty
> pkexec systemctl reset-failed mnt-seagate.mount
> pkexec systemctl restart mnt-seagate.automount
> ```
>
> Monta en `rw` con las opciones del `fstab` (uid 1000, `noatime`, `windows_names`), escritura
> probada, 3,7 TB con 818 GB usados (22 %). SMART: PASSED, 0 reasignados, 0 pendientes, 0
> errores CRC → hardware sano. Queda pendiente el `chkdsk D: /f /x` desde Windows y comprobar
> que el **Inicio rápido** sigue desactivado (causa recurrente del flag dirty); el aviso está
> en `Memoria-Compartida/buzon/2026-12-08_opencode-linux_para-hermes-windows_seagate-dirty-otra-vez.md`.
> ⚠️ El `ntfsfix -d` solo limpia el flag: **no sustituye** al `chkdsk` de Windows.

---

> 📁 Este playbook vive en `~/.config/opencode/documentacion/07-playbook-recuperacion.md`
> (activo) y `~/Config/opencode/documentacion/07-playbook-recuperacion.md` (backup, lo copia
> `sync-opencode.sh`). **No** va embebido en el instalador.
