#!/usr/bin/env bash
# ============================================================
# backup-completo.sh — Backup ORQUESTADO de OpenCode en un solo comando
#
# Encadena, en este orden, y aborta si falla un paso:
#   0. Refresco de datos dinámicos (kernel real → hardware-info.md, índice y heredoc)
#   1. Verificación del setup (check-setup-completo.sh)
#   2. Verificación de los manuales (check-documentacion.py)
#   3. Sync a Config/opencode/ + espejo de Obsidian + tarball + dotfiles
#      (sync-opencode.sh, que a su vez llama a backup-opencode.sh)
#   4. Comparación SHA256 activo == respaldo (aborta si algo difiere)
#   5. Comprobación bloqueante del espejo de Obsidian (--check)
#   6. Auditoría final: estructura, secretos en dotfiles, tarball (600/700 y
#      contenido), grafo de memoria y api-keys (aborta si hay fallos)
#
# Uso:
#   bash backup-completo.sh                 # avisa si un manual está desfasado
#   bash backup-completo.sh --estricto      # aborta si un manual está desfasado
#   bash backup-completo.sh --sin-docs      # omite la verificación de manuales
#   bash backup-completo.sh --sin-espejo    # omite la comprobación del vault
#
# Códigos de salida:  0 = correcto · 1 = fallo (abortado) · 2 = terminado con avisos
# ============================================================
set -uo pipefail

ACTIVO="$HOME/.config/opencode"
RESPALDO="$HOME/Config/opencode"
LOG="$ACTIVO/data/backup-completo.log"
LOCK="/tmp/opencode-backup-completo.lock"

SIN_DOCS=0
ESTRICTO=0
SIN_ESPEJO=0
AVISOS=0

for a in "$@"; do
    case "$a" in
        --sin-docs)    SIN_DOCS=1 ;;
        --estricto)    ESTRICTO=1 ;;
        --sin-espejo)  SIN_ESPEJO=1 ;;
        -h|--help)
            sed -n '3,24p' "$0" | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *)
            echo "❌ Opción desconocida: $a (usa --help)" >&2
            exit 1 ;;
    esac
done

# Evitar dos ejecuciones simultáneas
if [ -f "$LOCK" ]; then
    pid=$(cat "$LOCK" 2>/dev/null || true)
    if [ -n "${pid:-}" ] && kill -0 "$pid" 2>/dev/null; then
        echo "⚠️  Ya hay un backup-completo en curso (pid $pid). No se lanza otro."
        exit 1
    fi
fi
echo $$ > "$LOCK"
trap 'rm -f "$LOCK"' EXIT

mkdir -p "$(dirname "$LOG")"
log() { printf '%s %s\n' "$(date '+%d/%m/%Y %H:%M:%S')" "$*" | tee -a "$LOG"; }
paso() { log ""; log "── $* ──"; }
abortar() { log "❌ $*"; log "❌ BACKUP ABORTADO"; exit 1; }

log "═══════════ BACKUP COMPLETO DE OPENCODE — $(date '+%d/%m/%Y %H:%M') ═══════════"

# ─── 0. Refresco de datos dinámicos (kernel) ───
# Los manuales se quedan al día solos: el kernel real de `uname -r` se escribe en
# hardware-info.md, en el índice de hardware y en el heredoc del instalador, para
# que check-setup-completo.sh siga comparando activo == embebido sin desfases.
paso "0/7 · Refresco de datos dinámicos (kernel)"
python3 - "$ACTIVO" "$RESPALDO" << 'PYEOF' || abortar "no se pudieron refrescar los datos dinámicos"
import datetime, json, os, re, subprocess, sys

activo, respaldo = sys.argv[1], sys.argv[2]
md_path = os.path.join(activo, "documentacion", "hardware-info.md")
idx_path = os.path.join(activo, "data", "hardware", "index.json")
setup_path = os.path.join(respaldo, "sesion-opencode", "setup-opencode-completo.sh")
hoy = datetime.datetime.now().strftime("%d/%m/%Y")

def salida(cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=20).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""

kernel = salida(["uname", "-r"])
kernel_type = salida(["uname", "-v"])
if not kernel:
    print("⚠️  AVISO: no se pudo obtener el kernel real (uname -r)")
    sys.exit(0)

md = open(md_path, encoding="utf-8").read()
cambios = []

# Fila de la tabla del sistema: | CachyOS (Arch rolling) | X | x86_64 |
patron = re.compile(r"^\| (CachyOS[^|]*)\| ([^|]*?) \| x86_64 \|$", re.M)
m = patron.search(md)
if not m:
    print("⚠️  AVISO: no se encontró la fila del kernel en hardware-info.md")
else:
    actual = m.group(2).strip()
    if actual != kernel:
        md = md.replace(m.group(0), f"| {m.group(1)}| {kernel} | x86_64 |", 1)
        md = re.sub(r"(última vez, )\d{2}/\d{2}/\d{4}\)", rf"\g<1>{hoy})", md, count=1)
        md = re.sub(r"(Información actualizada:\*\* \d{2}/\d{2}/\d{4} \(kernel, )\d{2}/\d{2}/\d{4}\)",
                    rf"\g<1>{hoy})", md, count=1)
        md = re.sub(r"· rev\. \d{2}/\d{2}/\d{4}", f"· rev. {hoy}", md, count=1)
        open(md_path, "w", encoding="utf-8").write(md)
        cambios.append(f"kernel {actual} → {kernel}")

        # El heredoc del instalador debe seguir el manual al pie de la letra
        if os.path.exists(setup_path):
            setup = open(setup_path, encoding="utf-8").read()
            ini = 'cat > "$DIR_CONFIG/documentacion/hardware-info.md" << \'HWINFOEOF\'\n'
            try:
                i = setup.index(ini) + len(ini)
                j = setup.index("\nHWINFOEOF\n", i)
                if setup[i:j + 1] != md:
                    setup = setup[:i] + md + setup[j + 1:]
                    open(setup_path, "w", encoding="utf-8").write(setup)
                    cambios.append("heredoc HWINFOEOF del instalador sincronizado")
            except ValueError:
                print("⚠️  AVISO: heredoc HWINFOEOF no encontrado en el instalador")
        else:
            print("⚠️  AVISO: no se encontró setup-opencode-completo.sh")
    else:
        cambios.append(f"kernel al día ({kernel})")

# Índice de hardware: mismo dato real
if os.path.exists(idx_path):
    try:
        idx = json.load(open(idx_path, encoding="utf-8"))
        os_ = idx.setdefault("os", {})
        if os_.get("kernel") != kernel or os_.get("kernel_type") != kernel_type:
            os_["kernel"] = kernel
            os_["kernel_type"] = kernel_type
            idx.setdefault("meta", {})["note"] = (
                "Índice regenerado automáticamente con hardware-query.py · "
                f"kernel refrescado a mano el {hoy} (uname -r)")
            json.dump(idx, open(idx_path, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
            cambios.append("índice de hardware actualizado")
    except (OSError, ValueError) as e:
        print(f"⚠️  AVISO: no se pudo actualizar el índice de hardware ({e})")

print("✅ " + " · ".join(cambios))
PYEOF

# ─── 1. Verificación del setup ───
paso "1/7 · Verificación del setup (check-setup-completo.sh)"
bash "$ACTIVO/check-setup-completo.sh" || abortar "el setup no pasa la verificación"

# ─── 2. Verificación de los manuales ───
paso "2/7 · Verificación de los manuales (check-documentacion.py)"
if [ "$SIN_DOCS" = 1 ]; then
    log "⏭️  Omitida (--sin-docs)"
else
    # Se llama SIEMPRE con --estricto para poder distinguir "desfase" de "todo OK";
    # si no se pidió --estricto, el desfase solo genera aviso (rc 2 al final).
    if python3 "$ACTIVO/check-documentacion.py" --estricto; then
        log "✅ Manuales al día"
    else
        if [ "$ESTRICTO" = 1 ]; then
            abortar "manuales desfasados (modo --estricto)"
        fi
        log "⚠️  Manuales con desfases (se continúa; usa --estricto para abortar)"
        AVISOS=$((AVISOS+1))
    fi
fi

# ─── 3. Sync + espejo + tarball + dotfiles ───
paso "3/7 · Sync a Config/opencode/, espejo de Obsidian, tarball y dotfiles"
bash "$ACTIVO/sync-opencode.sh" || abortar "sync-opencode.sh falló"
log "✅ Sincronización, tarball y copia en dotfiles completados"

# ─── 4. Comparación activo == respaldo (SHA256) ───
paso "4/7 · Comparación activo == respaldo (SHA256)"
COMP_RESULT=$(python3 - "$ACTIVO" "$RESPALDO" << 'PYEOF'
import hashlib, os, sys

activo, respaldo = sys.argv[1], sys.argv[2]

SKIP_DIRS = {"backups", "sesion-opencode", "node_modules", "__pycache__",
             "models", "build", ".git", ".cache"}
SKIP_FILES = {"package.json", "package-lock.json", "service.json",
              "setup-opencode-completo.sh"}

def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for bloque in iter(lambda: fh.read(1 << 20), b""):
            h.update(bloque)
    return h.hexdigest()

def destino(rel):
    if rel == "AGENTS.md":
        return os.path.join(respaldo, "AGENTS.md")
    if rel.startswith("documentacion/"):
        return os.path.join(respaldo, "documentacion", os.path.basename(rel))
    if rel.startswith("data/memory/"):
        return os.path.join(respaldo, "data", "memory", os.path.basename(rel))
    return os.path.join(respaldo, "sesion-opencode", rel)

comparados, fallos = 0, []
for raiz, dirs, ficheros in os.walk(activo):
    rel_dir = os.path.relpath(raiz, activo)

    if rel_dir == ".":
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
    elif rel_dir == "data":
        # data/ es runtime: solo se respalda el grafo de memoria
        dirs[:] = ["memory"]
        continue
    elif rel_dir == os.path.join("data", "memory"):
        pass
    elif rel_dir.startswith("data" + os.sep):
        dirs[:] = []
        continue

    for f in ficheros:
        rel = os.path.normpath(os.path.join(rel_dir, f)) if rel_dir != "." else f
        if f in SKIP_FILES or ".bak" in f or f.endswith((".log", ".pyc", ".tar.gz")):
            continue
        if f.startswith("opencode-backup-"):
            continue
        origen = os.path.join(activo, rel)
        dst = destino(rel)
        comparados += 1
        if not os.path.exists(dst):
            fallos.append(f"FALTA en respaldo: {rel}")
            continue
        if sha256(origen) != sha256(dst):
            fallos.append(f"DIFIERE: {rel}")

print(f"COMPARADOS:{comparados}")
for f in fallos:
    print(f"FAIL:{f}")
PYEOF
)

COMP_N=$(echo "$COMP_RESULT" | grep '^COMPARADOS:' | cut -d: -f2)
COMP_FAILS=$(echo "$COMP_RESULT" | grep '^FAIL:' | sed 's/^FAIL://')

if [ -n "$COMP_FAILS" ]; then
    log "❌ El respaldo no coincide con la config activa:"
    echo "$COMP_FAILS" | while IFS= read -r linea; do log "   · $linea"; done
    abortar "comparación activo == respaldo con diferencias"
fi
log "✅ Activo == respaldo (${COMP_N:-0} ficheros idénticos)"

# ─── 5. Espejo de Obsidian bloqueante ───
paso "5/7 · Comprobación del espejo de Obsidian (sync-obsidian.sh --check)"
if [ "$SIN_ESPEJO" = 1 ]; then
    log "⏭️  Omitida (--sin-espejo)"
else
    bash "$ACTIVO/sync-obsidian.sh" --check >/dev/null 2>&1
    rc_esp=$?
    if [ "$rc_esp" -eq 0 ]; then
        log "✅ Vault de Obsidian sin desfases"
    elif [ "$rc_esp" -eq 2 ]; then
        log "⚠️  Vault de Obsidian no encontrado (¿MEGA desmontado?). Usa --sin-espejo para omitir."
        AVISOS=$((AVISOS+1))
    else
        abortar "el vault de Obsidian tiene desfases (ejecuta: bash $ACTIVO/sync-obsidian.sh)"
    fi
fi

# ─── 6. Auditoría final de artefactos y reglas de AGENTS.md ───
paso "6/7 · Auditoría final (estructura, secretos, tarball, grafo y api-keys)"
AUD_RESULT=$(python3 - "$ACTIVO" "$RESPALDO" << 'PYEOF'
import glob, json, os, re, stat, sys, tarfile, time

activo, respaldo = sys.argv[1], sys.argv[2]
dotfiles = os.path.expanduser("~/Documentos/dotfiles/opencode")
backup_dir = os.path.join(respaldo, "backups", "opencode")
fallos, avisos, oks = [], [], []

# 1) Estructura: nada de configs sueltos en la raíz del respaldo
for patron in ("opencode*.json", "cli.json"):
    for p in glob.glob(os.path.join(respaldo, patron)):
        fallos.append(f"config suelto en la raíz del respaldo: {os.path.basename(p)}")
oks.append("sin configs sueltos en la raíz del respaldo")

enlace = os.path.join(respaldo, "setup-opencode-completo.sh")
if os.path.islink(enlace):
    oks.append("enlace simbólico del setup correcto")
else:
    fallos.append("falta el enlace simbólico setup-opencode-completo.sh en la raíz del respaldo")

# Manuales numerados solo dentro de documentacion/
for base in (activo, respaldo):
    for raiz, dirs, ficheros in os.walk(base):
        if os.path.basename(raiz) == "documentacion" or "documentacion" in raiz.split(os.sep):
            continue
        for f in ficheros:
            if re.match(r"^\d{2}-.*\.md$", f):
                fallos.append(f"manual numerado fuera de documentacion/: {os.path.join(raiz, f)}")
if not any("manual numerado fuera" in f for f in fallos):
    oks.append("manuales numerados solo en documentacion/")

# 2) Secretos en la copia de dotfiles
if not os.path.isdir(dotfiles):
    avisos.append("no existe la copia de dotfiles (¿primer backup?)")
else:
    patrones = [
        re.compile(r"nvapi-[A-Za-z0-9_-]{15,}"),
        re.compile(r"oc_sk_[A-Za-z0-9_-]{15,}"),
        re.compile(r"(?<![A-Za-z0-9])sk-[A-Za-z0-9]{25,}"),
        re.compile(r"AEMET_API_KEY=[A-Za-z0-9]{15,}"),
    ]
    encontrados = []
    for raiz, dirs, ficheros in os.walk(dotfiles):
        dirs[:] = [d for d in dirs if d not in (".git", "node_modules")]
        for f in ficheros:
            if f.endswith(".md"):
                continue  # los manuales pueden citar patrones; no llevan claves reales
            p = os.path.join(raiz, f)
            try:
                if os.path.getsize(p) > 5 * 1024 * 1024:
                    continue
                txt = open(p, encoding="utf-8", errors="ignore").read()
            except OSError:
                continue
            if any(pat.search(txt) for pat in patrones):
                encontrados.append(os.path.relpath(p, dotfiles))
    if encontrados:
        fallos.append("claves de API en dotfiles: " + ", ".join(encontrados))
    else:
        oks.append("dotfiles sin claves de API")

    for nombre in ("service.json", ".env", "auth.json"):
        for p in glob.glob(os.path.join(dotfiles, "**", nombre), recursive=True):
            fallos.append(f"fichero sensible en dotfiles: {os.path.relpath(p, dotfiles)}")

    gi = os.path.join(os.path.dirname(dotfiles), ".gitignore")
    try:
        gitignore = open(gi, encoding="utf-8").read()
    except OSError:
        gitignore = ""
    antes = len(fallos)
    for regla in ("**/*.env", "**/auth.json", "**/service.json", "**/credenciales/",
                  "**/backups/**/*.tar.gz"):
        if regla not in gitignore:
            fallos.append(f"falta la regla {regla} en el .gitignore de dotfiles")
    if len(fallos) == antes:
        oks.append(".gitignore de dotfiles con las reglas obligatorias")

    setup_dot = os.path.join(dotfiles, "sesion-opencode", "setup-opencode-completo.sh")
    if os.path.exists(setup_dot):
        txt = open(setup_dot, encoding="utf-8", errors="ignore").read()
        if "AEMET_API_KEY=TU_CLAVE_AQUI" not in txt:
            fallos.append("la copia del setup en dotfiles no está saneada (falta TU_CLAVE_AQUI)")
        elif re.search(r"AEMET_API_KEY=ey[A-Za-z0-9]", txt):
            fallos.append("la copia del setup en dotfiles contiene la clave AEMET real")
        else:
            oks.append("copia del setup en dotfiles saneada")
    else:
        avisos.append("no hay copia del setup en dotfiles")

# 3) Tarball más reciente: permisos y contenido
tars = glob.glob(os.path.join(backup_dir, "*.tar.gz"))
if not tars:
    fallos.append("no se encontró ningún tarball de backup")
else:
    tar = max(tars, key=os.path.getmtime)
    if time.time() - os.path.getmtime(tar) > 3600:
        avisos.append(f"el tarball más reciente tiene más de 1 h: {os.path.basename(tar)}")
    if stat.S_IMODE(os.stat(tar).st_mode) != 0o600:
        fallos.append(f"el tarball no tiene permisos 600: {os.path.basename(tar)}")
    else:
        oks.append("tarball con permisos 600")
    if stat.S_IMODE(os.stat(backup_dir).st_mode) != 0o700:
        fallos.append("el directorio de tarballs no tiene permisos 700")
    else:
        oks.append("directorio de tarballs con permisos 700")
    requeridos = ["credenciales/auth.json", "credenciales/api-keys-opencode.md",
                  "data/memory/memory.jsonl"]
    antes = len(fallos)
    try:
        with tarfile.open(tar) as tf:
            nombres = ["/".join(n.split("/")[1:]) if n.startswith("./") else n for n in tf.getnames()]
        for req in requeridos:
            if req not in nombres:
                fallos.append(f"falta {req} dentro del tarball")
        if not any(n.endswith("-restore.sh") for n in nombres):
            fallos.append("falta el restore.sh dentro del tarball")
        if len(fallos) == antes:
            oks.append("tarball completo (credenciales, api-keys, memoria y restore)")
    except (OSError, tarfile.TarError):
        fallos.append("no se pudo leer el tarball")

# 4) Grafo de memoria: activo, respaldo y una sola copia en dotfiles
mem_act = os.path.join(activo, "data", "memory", "memory.jsonl")
mem_res = os.path.join(respaldo, "data", "memory", "memory.jsonl")
if not os.path.exists(mem_act):
    fallos.append("no existe el grafo de memoria activo")
elif not os.path.exists(mem_res):
    fallos.append("no existe la copia estable del grafo en el respaldo")
else:
    oks.append("grafo de memoria en activo y respaldo")
copias = glob.glob(os.path.join(dotfiles, "data", "memory", "*.jsonl"))
if len(copias) > 1:
    fallos.append(f"el grafo está duplicado en dotfiles ({len(copias)} copias)")
elif len(copias) == 1:
    oks.append("una sola copia del grafo en dotfiles")

# 5) api-keys al día con auth.json y .env
doc = os.path.expanduser("~/Documentos/api-keys-opencode.md")
try:
    txt_doc = open(doc, encoding="utf-8").read()
except OSError:
    txt_doc = ""
if txt_doc:
    faltan = []
    try:
        auth = json.load(open(os.path.expanduser("~/.local/share/opencode/auth.json")))
        for prov, conf in auth.items():
            clave = (conf or {}).get("key", "")
            if clave and clave != "local" and clave not in txt_doc:
                faltan.append(f"auth.json:{prov}")
    except (OSError, ValueError):
        avisos.append("no se pudo leer auth.json")
    try:
        env = open(os.path.join(activo, ".env"), encoding="utf-8").read()
        for var in ("AEMET_API_KEY", "OPENCODE_GO_ONLYOFFICE_KEY"):
            m = re.search(rf"^{var}=(\S+)$", env, re.M)
            if m and m.group(1) not in txt_doc:
                faltan.append(f".env:{var}")
    except OSError:
        pass
    if faltan:
        avisos.append("api-keys-opencode.md desactualizado: faltan " + ", ".join(faltan))
    else:
        oks.append("api-keys-opencode.md al día con auth.json y .env")
else:
    avisos.append("no se encontró ~/Documentos/api-keys-opencode.md")

print(f"OKS:{len(oks)}")
for f in fallos:
    print(f"FAIL:{f}")
for a in avisos:
    print(f"AVISO:{a}")
sys.exit(1 if fallos else (2 if avisos else 0))
PYEOF
)
rc_aud=$?
[ -n "$AUD_RESULT" ] && echo "$AUD_RESULT" | while IFS= read -r linea; do log "   $linea"; done
if [ "$rc_aud" -eq 1 ]; then
    abortar "la auditoría final ha encontrado fallos (ver líneas ❌ de arriba)"
elif [ "$rc_aud" -eq 2 ]; then
    log "⚠️  Auditoría con avisos: revisa y corrige antes de publicar"
    AVISOS=$((AVISOS+1))
else
    log "✅ Auditoría final correcta (estructura, secretos, tarball, grafo y api-keys)"
fi

# ─── Resumen ───
log ""
if [ "$AVISOS" -gt 0 ]; then
    log "⚠️  BACKUP COMPLETADO CON $AVISOS AVISO(S) — revisa $LOG"
    exit 2
fi
log "✅✅✅ BACKUP COMPLETO CORRECTO: setup · manuales · sync · hash · espejo · auditoría · tarball · dotfiles"
exit 0
