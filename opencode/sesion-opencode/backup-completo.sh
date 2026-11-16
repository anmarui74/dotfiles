#!/usr/bin/env bash
# ============================================================
# backup-completo.sh — Backup ORQUESTADO de OpenCode en un solo comando
#
# Encadena, en este orden, y aborta si falla un paso:
#   1. Verificación del setup (check-setup-completo.sh)
#   2. Verificación de los manuales (check-documentacion.py)
#   3. Sync a Config/opencode/ + espejo de Obsidian + tarball + dotfiles
#      (sync-opencode.sh, que a su vez llama a backup-opencode.sh)
#   4. Comparación SHA256 activo == respaldo (aborta si algo difiere)
#   5. Comprobación bloqueante del espejo de Obsidian (--check)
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

# ─── 1. Verificación del setup ───
paso "1/5 · Verificación del setup (check-setup-completo.sh)"
bash "$ACTIVO/check-setup-completo.sh" || abortar "el setup no pasa la verificación"

# ─── 2. Verificación de los manuales ───
paso "2/5 · Verificación de los manuales (check-documentacion.py)"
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
paso "3/5 · Sync a Config/opencode/, espejo de Obsidian, tarball y dotfiles"
bash "$ACTIVO/sync-opencode.sh" || abortar "sync-opencode.sh falló"
log "✅ Sincronización, tarball y copia en dotfiles completados"

# ─── 4. Comparación activo == respaldo (SHA256) ───
paso "4/5 · Comparación activo == respaldo (SHA256)"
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
paso "5/5 · Comprobación del espejo de Obsidian (sync-obsidian.sh --check)"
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

# ─── Resumen ───
log ""
if [ "$AVISOS" -gt 0 ]; then
    log "⚠️  BACKUP COMPLETADO CON $AVISOS AVISO(S) — revisa $LOG"
    exit 2
fi
log "✅✅✅ BACKUP COMPLETO CORRECTO: setup · manuales · sync · hash · espejo · tarball · dotfiles"
exit 0
