#!/usr/bin/env bash
# sync-opencode.sh — Sincroniza .config/opencode/ → Config/opencode/ + regenera backup
# Uso: bash sync-opencode.sh          (manual con output)
#      bash sync-opencode.sh --quiet  (via systemd, solo log)
# -------------------------------------------------------------------
# Sigue la estructura de backup definida en AGENTS.md

set -euo pipefail

HOME_DIR="$HOME"
CONFIG_ACTIVO="$HOME_DIR/.config/opencode"
CONFIG_BACKUP="$HOME_DIR/Config/opencode"
SESION_DIR="${CONFIG_BACKUP}/sesion-opencode"
DOC_DIR="${CONFIG_BACKUP}/documentacion"
LOG_FILE="$CONFIG_ACTIVO/data/sync.log"
LOCK_FILE="/tmp/opencode-sync.lock"
QUIET="${1:-}"

# Evitar ejecuciones simultáneas
if [ -f "$LOCK_FILE" ]; then
    pid=$(cat "$LOCK_FILE" 2>/dev/null)
    if kill -0 "$pid" 2>/dev/null; then
        [ "$QUIET" != "--quiet" ] && echo "⚠️  Ya hay una sincronización en curso."
        exit 0
    fi
fi
echo $$ > "$LOCK_FILE"
trap 'rm -f "$LOCK_FILE"' EXIT

mkdir -p "$CONFIG_ACTIVO/data" "$CONFIG_ACTIVO/documentacion" "$SESION_DIR" "$DOC_DIR"

log() {
    echo "[$(date '+%d/%m/%Y %H:%M:%S')] $*" >> "$LOG_FILE"
    [ "$QUIET" != "--quiet" ] && echo "$*" || true
}

# ─── 1. Copiar archivos críticos de config a sesion-opencode ───
# ⚠️ SIEMPRE con `-p` / `-a`: sin preservar el mtime, este script (que corre cada
# 30 min) reescribe la fecha de TODA la copia de seguridad y los espejos de
# backup-rs (SEAGATE, PortableSSD) la ven como "modificada" y la recopian entera
# en cada pasada (~100 MB por ciclo y desgaste inútil del disco).
log "🔄 Sincronizando .config/opencode/ → Config/opencode/sesion-opencode/..."

for f in "$CONFIG_ACTIVO"/*.json "$CONFIG_ACTIVO"/*.sh "$CONFIG_ACTIVO"/*.js "$CONFIG_ACTIVO"/*.py "$CONFIG_ACTIVO"/*.yaml "$CONFIG_ACTIVO"/.env "$CONFIG_ACTIVO"/.gitignore; do
    [ -f "$f" ] || continue
    base=$(basename "$f")
    case "$base" in
        package.json|package-lock.json|service.json) continue ;;
    esac
    cp -p "$f" "$SESION_DIR/" 2>/dev/null || true
done

# Los scripts que viven en la RAÍZ del respaldo deben reflejar los activos. Sin esto,
# `bash ~/Config/opencode/backup-opencode.sh` (la vía manual) ejecuta una versión ANTIGUA
# del script y deshace cambios recientes (p. ej. el chmod 600 del tarball).
# La copia va por temporal + mv: si no, al copiarse sync-opencode.sh a sí mismo mientras
# bash lo está leyendo, el intérprete tropieza con el fichero a medio reescribir
# («error de sintaxis cerca del elemento inesperado»).
for s in backup-opencode.sh sync-opencode.sh sync-obsidian.sh; do
    if [ -f "$CONFIG_ACTIVO/$s" ]; then
        if cp -p "$CONFIG_ACTIVO/$s" "$CONFIG_BACKUP/.$s.tmp" 2>/dev/null; then
            mv -f "$CONFIG_BACKUP/.$s.tmp" "$CONFIG_BACKUP/$s" 2>/dev/null || rm -f "$CONFIG_BACKUP/.$s.tmp"
        fi
    fi
done

# AGENTS.md es configuración (no manual): se respalda en la raíz de Config/opencode/
if [ -f "$CONFIG_ACTIVO/AGENTS.md" ]; then
    cp -p "$CONFIG_ACTIVO/AGENTS.md" "$CONFIG_BACKUP/AGENTS.md" 2>/dev/null || true
fi

# Eliminar restos de configuración en la raíz del respaldo. OpenCode SOLO lee la config
# de sus rutas oficiales (global ~/.config/opencode/, OPENCODE_CONFIG, .opencode/);
# ver wiki https://opencode.ai/docs/config/#locations
rm -f "$CONFIG_BACKUP"/opencode.json "$CONFIG_BACKUP"/opencode-local.json \
      "$CONFIG_BACKUP"/opencode-cloud.json "$CONFIG_BACKUP"/tui.json 2>/dev/null || true

# Manuales de configuración: ~/.config/opencode/documentacion/ → ~/Config/opencode/documentacion/
if [ -d "$CONFIG_ACTIVO/documentacion" ]; then
    cp -p "$CONFIG_ACTIVO/documentacion/"*.md "$DOC_DIR/" 2>/dev/null || true
fi

# Eliminar manuales obsoletos que pudieran quedar en sesion-opencode
rm -f "$SESION_DIR"/*.md 2>/dev/null || true

# service.json es la password del servicio local V2 (copia viva en
# ~/.local/state/opencode/): un secreto que NUNCA debe ir a Config/opencode/ (de ahí
# pasaría a dotfiles). Defensa en profundidad por si existía de antes.
rm -f "$SESION_DIR/service.json" "$CONFIG_BACKUP/service.json" 2>/dev/null || true

# Directorios (sin data/, models/, node_modules/) — sincronizar: borrar destino antes
# para que la copia refleje exactamente el origen (elimina obsoletos)
for dir in commands prompts skills skills-disabled plugins instructions; do
    if [ -d "$CONFIG_ACTIVO/$dir" ]; then
        rm -rf "${SESION_DIR:?}/$dir"
        cp -a "$CONFIG_ACTIVO/$dir" "$SESION_DIR/" 2>/dev/null || true
    fi
done

# Plugin de voz
if [ -d "$CONFIG_ACTIVO/opencode-voice-modified" ]; then
    rm -rf "$SESION_DIR/opencode-voice-modified"
    cp -a "$CONFIG_ACTIVO/opencode-voice-modified" "$SESION_DIR/opencode-voice-modified"
    log "✅ Plugin de voz sincronizado"
fi

log "✅ Archivos sincronizados"

# ─── 1b. Espejar manuales en el vault de Obsidian (si existe) ───
if [ -f "$CONFIG_ACTIVO/sync-obsidian.sh" ]; then
    bash "$CONFIG_ACTIVO/sync-obsidian.sh" --quiet || true
fi

# ─── 1c. Publicar en la memoria compartida lo que saben OpenCode y MiMoCode ───
# El publicador vive dentro del vault; si el vault no esta montado, se omite sin ruido.
PUBLICADOR="$HOME/MEGA/Obsidian/armarui74/Memoria-Compartida/herramientas/publicar.py"
if [ -f "$PUBLICADOR" ]; then
    python3 "$PUBLICADOR" >/dev/null 2>&1 \
        && log "✅ Memoria compartida al dia (grafos de OpenCode y MiMoCode)"
fi

# ─── 2. Regenerar backup (simple: la verificación la hace backup-completo.sh) ───
log "📦 Regenerando tarball de backup..."
bash "$CONFIG_ACTIVO/backup-opencode.sh" --simple 2>&1 | tail -1
log "✅ Backup regenerado"

log "─────────────────────────────────────"
