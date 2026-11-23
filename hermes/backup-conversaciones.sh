#!/usr/bin/env bash
# Respaldo del histórico de conversaciones de Hermes (state.db), aparte del tarball de configuración.
#
# Por qué aparte: state.db son ~200 MB y está abierto mientras el gateway corre, así que no entra en
# hermes-backup-*.tar.gz (13 MB, 30 min) ni viaja en la publicación del dual boot. Aquí se copia en
# caliente con `sqlite3 .backup` (copia consistente, incluye el WAL), se verifica y se comprime.
#
# Uso:  bash ~/Config/hermes/backup-conversaciones.sh [--forzar]
# Salidas: 0 conforme · 3 perfil secundario · 6 copia no verificada
set -euo pipefail
umask 077

HERMES_ACTIVO="${HERMES_HOME:-$HOME/.hermes}"
HERMES_CANONICO="$HOME/.hermes"
DESTINO="$HOME/Config/hermes/backups/conversaciones"
EXTERNO="/mnt/seagate/Backups-Hermes/conversaciones"
LOG="$HOME/Config/hermes/logs/conversaciones.log"
RETENCION=7          # copias que se conservan (local y externo)
MIN_INTERVALO=3600   # no repetir si ya hay una copia de la última hora (salvo --forzar)

mkdir -p "$DESTINO" "$(dirname "$LOG")"; chmod 700 "$DESTINO"
log() { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "$LOG"; }

# Nunca respaldar la base de un perfil secundario (mismo criterio que sync-hermes.sh).
if [ "$HERMES_ACTIVO" != "$HERMES_CANONICO" ]; then
    log "ABORTADO: HERMES_HOME apunta a $HERMES_ACTIVO (perfil secundario)"
    exit 3
fi

ORIGEN="$HERMES_ACTIVO/state.db"
[ -f "$ORIGEN" ] || { log "ABORTADO: no existe $ORIGEN"; exit 6; }

if [ "${1:-}" != "--forzar" ]; then
    ULTIMA=$(find "$DESTINO" -maxdepth 1 -name 'state-*.db.zst' -newermt "-${MIN_INTERVALO} seconds" | head -1)
    if [ -n "$ULTIMA" ]; then
        log "ya hay copia reciente ($(basename "$ULTIMA")); nada que hacer (usa --forzar)"
        exit 0
    fi
fi

TS=$(date +%Y%m%d-%H%M%S)
TMP=$(mktemp -d "$HOME/.hermes/cache/scratch/conv-XXXX")
trap 'rm -rf "$TMP"' EXIT

log "copiando $ORIGEN ($(du -h "$ORIGEN" | cut -f1))..."
sqlite3 "$ORIGEN" ".backup '$TMP/state-$TS.db'"

INTEGRIDAD=$(sqlite3 "$TMP/state-$TS.db" "PRAGMA integrity_check;" | head -1)
if [ "$INTEGRIDAD" != "ok" ]; then
    log "FALLO: integrity_check = $INTEGRIDAD"; exit 6
fi
MENSAJES=$(sqlite3 "$TMP/state-$TS.db" "select count(*) from messages;" 2>/dev/null || echo "?")

zstd -19 --rm -T0 -q "$TMP/state-$TS.db"
mv "$TMP/state-$TS.db.zst" "$DESTINO/"
(cd "$DESTINO" && sha256sum "state-$TS.db.zst" > "state-$TS.db.zst.sha256")
chmod 600 "$DESTINO/state-$TS.db.zst" "$DESTINO/state-$TS.db.zst.sha256"
log "ok: state-$TS.db.zst ($(du -h "$DESTINO/state-$TS.db.zst" | cut -f1), $MENSAJES mensajes, integridad ok)"

# Segunda copia en el disco externo (fuera de HermesSync: el canal del dual boot solo lleva los
# árboles de estado, y un .db de 200 MB no debe entrar ahí).
if mountpoint -q /mnt/seagate 2>/dev/null; then
    mkdir -p "$EXTERNO"; chmod 700 "$EXTERNO" 2>/dev/null || true
    cp -f "$DESTINO/state-$TS.db.zst" "$DESTINO/state-$TS.db.zst.sha256" "$EXTERNO/"
    log "copia externa: $EXTERNO"
else
    log "aviso: /mnt/seagate no está montado; solo copia local"
fi

# Retención: conservar las N más recientes en cada sitio.
for DIR in "$DESTINO" "$EXTERNO"; do
    [ -d "$DIR" ] || continue
    ls -1t "$DIR"/state-*.db.zst 2>/dev/null | tail -n +$((RETENCION + 1)) | while read -r viejo; do
        rm -f "$viejo" "$viejo.sha256"; log "podado: $(basename "$viejo")"
    done
done

log "fin"
