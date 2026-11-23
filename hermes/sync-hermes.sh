#!/usr/bin/env bash
# sync-hermes.sh — Respaldo COMPLETO de Hermes: sincroniza, archiva, verifica, espeja y audita
# Uso: bash sync-hermes.sh          (manual, con salida)
#      bash sync-hermes.sh --quiet  (vía systemd, solo log)
# ---------------------------------------------------------------------------
# Sigue el esquema definido en ~/Config/hermes/AGENTS.md.
# Este script y backup-hermes.sh comprueban, en CADA ejecución, los cuatro puntos:
#   1. El tarball existe y su contenido es idéntico a la configuración VIVA (sha256,
#      permisos 600, credenciales 600, sin perfiles secundarios).
#   2. La copia saneada de dotfiles no lleva claves de API.
#   3. El espejo de la documentación en el vault de Obsidian se refresca.
#   4. La auditoría del manual contra la config viva da 0 desfases.
# Códigos de salida: 0 bien · 1 fallo del backup · 3 perfil secundario
#                    4 documentación desfasada · 5 espejo fallido · 6 tarball no conforme

set -euo pipefail

HERMES_ACTIVO="${HERMES_HOME:-$HOME/.hermes}"
BACKUP_BASE="$HOME/Config/hermes"
SESION_DIR="${BACKUP_BASE}/sesion-hermes"
LOG_FILE="${BACKUP_BASE}/sync.log"
LOCK_FILE="${BACKUP_BASE}/.sync.lock"
QUIET="${1:-}"

# El respaldo canónico es SIEMPRE el del perfil activo de Antonio (~/.hermes).
# Si se lanza desde una sesión de otro perfil (p. ej. ~/.hermes/profiles/<name>),
# HERMES_HOME apunta a ese perfil y el tarball/sesion-hermes quedarían con la
# config equivocada: se aborta salvo autorización explícita.
HERMES_CANONICO="$HOME/.hermes"
if [ "$(readlink -f "$HERMES_ACTIVO")" != "$(readlink -f "$HERMES_CANONICO")" ] && [ "${SYNC_PERMITIR_PERFIL:-0}" != "1" ]; then
    msg="❌ sync-hermes: HERMES_HOME apunta a $HERMES_ACTIVO, no a $HERMES_CANONICO (perfil secundario). Respaldo ABORTADO para no contaminar sesion-hermes/ y el tarball. Usa SYNC_PERMITIR_PERFIL=1 si de verdad quieres respaldar ese perfil."
    echo "[$(date '+%d/%m/%Y %H:%M:%S')] $msg" >> "$LOG_FILE"
    echo "$msg" >&2
    exit 3
fi

# Evitar ejecuciones simultáneas
if [ -f "$LOCK_FILE" ]; then
    pid="$(cat "$LOCK_FILE" 2>/dev/null || true)"
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        [ "$QUIET" != "--quiet" ] && echo "⚠️  Ya hay una sincronización en curso."
        exit 0
    fi
fi
echo $$ > "$LOCK_FILE"
trap 'rm -f "$LOCK_FILE"' EXIT

mkdir -p "$BACKUP_BASE" "$SESION_DIR"

log() {
    echo "[$(date '+%d/%m/%Y %H:%M:%S')] $*" >> "$LOG_FILE"
    if [ "$QUIET" != "--quiet" ]; then echo "$*"; fi
}

log "🔄 Sincronizando ${HERMES_ACTIVO}/ → ${SESION_DIR}/"

# Copia canónica de los ficheros de configuración y credenciales
for f in config.yaml .env auth.json SOUL.md; do
    if [ -f "${HERMES_ACTIVO}/${f}" ]; then
        cp -p "${HERMES_ACTIVO}/${f}" "${SESION_DIR}/${f}"
    fi
done
chmod 700 "$SESION_DIR" 2>/dev/null || true
find "$SESION_DIR" -maxdepth 1 -type f \( -name '.env' -o -name 'auth.json' \) -exec chmod 600 {} + 2>/dev/null || true

# Los scripts de la raíz del respaldo deben reflejar los activos que hay en disco
for s in backup-hermes.sh sync-hermes.sh check-setup-completo.sh bootstrap-hermes.sh \
         hermes-modelos-viables.sh hermes-modelos-viables.py hermes-parche-ctrlq.sh \
         lm-studio-watchdog.sh hermes-nvidia-aliases.sh hermes-nvidia-aliases.py \
         hermes-auditoria-manual.sh hermes-auditoria-manual.py \
         espejo-vault.sh espejo-vault.py \
         lm-studio-gui.sh lm-studio-gui-run.sh instalar-stack-voz.sh; do
    if [ -f "${BACKUP_BASE}/${s}" ]; then
        cp -p "${BACKUP_BASE}/${s}" "${SESION_DIR}/${s}"
    fi
done

# Esquema de dual boot (Linux ↔ Windows) al respaldo canónico
if [ -d "${BACKUP_BASE}/dual-boot" ]; then
    rsync -a --delete "${BACKUP_BASE}/dual-boot/" "${SESION_DIR}/dual-boot/"
fi

# Parches locales del CLI y unidades systemd propias al respaldo canónico
for d in parches units; do
    if [ -d "${BACKUP_BASE}/${d}" ]; then
        rsync -a --delete "${BACKUP_BASE}/${d}/" "${SESION_DIR}/${d}/"
    fi
done

log "✅ Archivos sincronizados"

# Regenerar el tarball. Dentro de backup-hermes.sh van, en este orden: check-setup-completo,
# archivado, verificación del tarball contra lo vivo, copia saneada de dotfiles, espejo de
# Obsidian y auditoría del manual. El código de salida dice qué falló.
log "📦 Regenerando tarball y verificando esquema, espejo y documentación..."
BACKUP_LOG="${BACKUP_BASE}/logs/backup-ultimo.log"
mkdir -p "${BACKUP_BASE}/logs"
if bash "${BACKUP_BASE}/backup-hermes.sh" > "$BACKUP_LOG" 2>&1; then
    log "✅ Backup regenerado: $(grep -E 'Tarball creado' "$BACKUP_LOG" | tail -1 | sed 's/^ *//' || echo ok)"
    log "✅ Tarball verificado contra la config viva · dotfiles sin claves · espejo de Obsidian al día · auditoría sin desfases"
else
    code=$?
    case "$code" in
        3) razon="perfil secundario: HERMES_HOME no es ~/.hermes";;
        4) razon="DOCUMENTACIÓN DESFASADA respecto a la config viva (corrige AGENTS.md y sus copias)";;
        5) razon="el espejo del vault de Obsidian no se actualizó (¿MEGA sin montar?)";;
        6) razon="el tarball no pasa la verificación contra la config viva";;
        *) razon="fallo del backup o de check-setup-completo";;
    esac
    log "❌ BACKUP NO CONFORME: $razon (detalle: $BACKUP_LOG)"
    tail -12 "$BACKUP_LOG" | sed 's/^/   /' >> "$LOG_FILE"
    exit "$code"
fi

log "─────────────────────────────────────"
