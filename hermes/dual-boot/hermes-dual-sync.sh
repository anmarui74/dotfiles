#!/usr/bin/env bash
#==============================================================================
# hermes-dual-sync.sh — Estado compartido de Hermes entre Linux y Windows
# (equipos en dual boot: nunca están encendidos a la vez)
#
# Uso:
#   hermes-dual-sync.sh auto              # importa si hay algo más nuevo y publica
#   hermes-dual-sync.sh import            # trae el estado del otro sistema
#   hermes-dual-sync.sh export            # publica el estado de este sistema
#   hermes-dual-sync.sh estado            # muestra el estado de la carpeta común
#   hermes-dual-sync.sh semilla           # genera la semilla de configuración (a petición; no se recrea sola)
#   hermes-dual-sync.sh listar-historico  # copias guardadas en el historial
#   hermes-dual-sync.sh restaurar <host> <epoch>
#
# Opciones: --quiet --forzar --semilla --reiniciar-gateway --sin-import
#
# Esquema: ~/Config/hermes/AGENTS.md (sección "Dual boot")
#==============================================================================

set -uo pipefail

HERMES_HOME_DIR="${HERMES_HOME:-$HOME/.hermes}"
CONF_FILE="$HOME/.config/hermes-dual-sync.conf"
ESTADO_LOCAL_DIR="$HERMES_HOME_DIR/.dual-sync"
ESTADO_LOCAL_JSON="$ESTADO_LOCAL_DIR/estado.json"
BACKUPS_LOCALES="$ESTADO_LOCAL_DIR/backups"
LOCK_FILE="$ESTADO_LOCAL_DIR/.sync.lock"
HOST_ACTUAL="$(hostname -s 2>/dev/null || echo linux)"

# --- Configuración por defecto (se sobreescribe con $CONF_FILE) --------------
COMUN_MONTADO="${COMUN_MONTADO:-}"          # p.ej. /mnt/seagate si ya está montado
PUNTO_MONTAJE="/mnt/seagate"                # destino fstab del disco compartido
UUID_DISCO="A472BB2A72BB005A"               # disco SEAGATE (NTFS)
SUBDIR="HermesSync"                         # carpeta dentro del disco
RETENCION=15                                # copias históricas por host (indicación de Antonio, 13/10/2026)
DIAS_MIN_PODA=7                             # nunca se poda nada con menos de estos días (misma regla en Windows)
DIAS_BACKUP_LOCAL=10                        # días de backups locales previos al import

# shellcheck disable=SC1090
[ -f "$CONF_FILE" ] && . "$CONF_FILE"

QUIET="no"; FORZAR="no"; CON_SEMILLA="no"; REINICIAR_GATEWAY="no"; SIN_IMPORT="no"
COMUN_FORZADO=""
SOLO_SI_CAMBIA="no"; ACCION=""
MARCA_PUBLICACION="$ESTADO_LOCAL_DIR/.ultima-publicacion"

#==============================================================================
# Utilidades
#==============================================================================
log()  { echo "[$(date '+%d/%m/%Y %H:%M:%S')] $*" >> "$LOG_FILE" 2>/dev/null; [ "$QUIET" = "no" ] && echo "$*"; return 0; }
avisar(){ [ "$QUIET" = "no" ] && echo "$*"; return 0; }
morir() { echo "ERROR: $*" >&2; [ -n "${LOG_FILE:-}" ] && echo "[$(date '+%d/%m/%Y %H:%M:%S')] ERROR: $*" >> "$LOG_FILE"; exit 1; }

json_get() {  # json_get <fichero> <clave>
    python3 - "$1" "$2" <<'PY' 2>/dev/null
import json,sys
try:
    with open(sys.argv[1], encoding='utf-8-sig') as fh:
        print(json.load(fh).get(sys.argv[2], ""))
except Exception:
    print("")
PY
}

#==============================================================================
# Carpeta común: localizar / montar / comprobar
#==============================================================================
montar_comun() {
    local mnt="" intento
    if [ -n "$COMUN_FORZADO" ]; then COMUN="$COMUN_FORZADO"; return 0; fi

    # El disco está en fstab con `x-systemd.automount`: el montaje real sólo ocurre
    # cuando alguien toca el punto de montaje.  Un `mount` suelto no sirve (sin
    # privilegios) y udisksctl necesita una sesión gráfica que en el arranque todavía
    # no existe, así que hay que forzar el acceso y darle unos segundos a systemd.
    # (Sin esto el import de arranque no veía el disco: montó a las 10:47:43 cuando el
    #  import había corrido a las 10:44:26 — y salía como éxito sin hacer nada.)
    for intento in $(seq 1 12); do
        mnt="$(findmnt -rn -S "UUID=$UUID_DISCO" -o TARGET 2>/dev/null | head -1)"
        [ -n "$mnt" ] && break
        if [ -d "$PUNTO_MONTAJE" ]; then
            ls "$PUNTO_MONTAJE" >/dev/null 2>&1 || true     # dispara el automount
            mnt="$(findmnt -rn -S "UUID=$UUID_DISCO" -o TARGET 2>/dev/null | head -1)"
            [ -n "$mnt" ] && break
        fi
        if [ "$intento" = "4" ] && command -v udisksctl >/dev/null 2>&1; then
            udisksctl mount -b "/dev/disk/by-uuid/$UUID_DISCO" >/dev/null 2>&1 || true
        fi
        sleep 1
    done
    [ -n "$mnt" ] || return 1
    COMUN="$mnt/$SUBDIR"
    return 0
}

preparar_comun() {
    if ! montar_comun; then
        if [ "$QUIET" = "si" ] || [ "$ACCION" = "auto" ]; then
            # Deja rastro en el journal aunque vaya con --quiet: antes salía en silencio
            # con éxito y un import de arranque que no encontraba el disco era
            # indistinguible de uno que sí se había hecho.
            echo "[$(date '+%d/%m/%Y %H:%M:%S')] AVISO dual-sync ($ACCION): el disco compartido (UUID=$UUID_DISCO) no está montado; no hay nada que sincronizar." >&2
            exit 0
        fi
        morir "no encuentro el disco compartido (UUID=$UUID_DISCO) montado. ¿Está conectado el disco SEAGATE?"
    fi
    mkdir -p "$COMUN" 2>/dev/null || morir "no puedo crear $COMUN (¿montaje en solo lectura? Si Windows se apagó con 'inicio rápido', el NTFS queda sucio)"
    mkdir -p "$COMUN/estado" "$COMUN/historial" "$COMUN/logs" 2>/dev/null || true
    if [ ! -f "$COMUN/.hermes-sync" ]; then
        printf 'protocolo=1\ncreado=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" > "$COMUN/.hermes-sync" 2>/dev/null || true
    fi
    if [ ! -w "$COMUN/estado" ]; then
        ESCRIBIBLE="no"
    else
        ESCRIBIBLE="si"
    fi
    mkdir -p "$ESTADO_LOCAL_DIR" "$BACKUPS_LOCALES" 2>/dev/null || true
    LOG_FILE="$COMUN/logs/$HOST_ACTUAL.log"
}

#==============================================================================
# Estado local (marca de último import/export)
#==============================================================================
leer_local() {
    ULTIMO_IMPORT_EPOCH="$(json_get "$ESTADO_LOCAL_JSON" ultimo_import_epoch)"
    [ -z "$ULTIMO_IMPORT_EPOCH" ] && ULTIMO_IMPORT_EPOCH=0
}

guardar_local() {  # guardar_local <epoch>
    python3 - "$ESTADO_LOCAL_JSON" "$1" "$HOST_ACTUAL" <<'PY'
import json,sys,os,datetime
ruta, epoch, host = sys.argv[1], int(sys.argv[2]), sys.argv[3]
datos = {}
if os.path.exists(ruta):
    try:
        datos = json.load(open(ruta, encoding='utf-8'))
    except Exception:
        datos = {}
datos.update({
    "host": host,
    "ultimo_import_epoch": epoch,
    "ultimo_import_utc": datetime.datetime.fromtimestamp(epoch, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ') if epoch else None,
})
os.makedirs(os.path.dirname(ruta), exist_ok=True)
tmp = ruta + '.tmp'
with open(tmp, 'w', encoding='utf-8') as fh:
    json.dump(datos, fh, indent=2, ensure_ascii=False)
os.replace(tmp, ruta)
PY
}

#==============================================================================
# Ficheros que viajan
#==============================================================================
# notas/ viaja desde 17/11/2026: los hechos de consulta (p. ej. familia.md) vivian solo en
# Linux; editados en Windows sin que este arbol viaje, el import los pisaria sin avisar.
ARBOLES=(sessions memories skills cron notas)
EXCL_ARBOLES=(--exclude='*.lock' --exclude='executions.db*' --exclude='ticker_heartbeat' --exclude='ticker_last_success' --exclude='output/')
FICHEROS=(state.db kanban.db SOUL.md)

#==============================================================================
# CANAL: vaciado a disco y comprobación de que lo publicado está entero
#==============================================================================
# Motivo (22/10/2026): un cuelgue de la GPU (Xid 79, «fallen off the bus», 17:44)
# tumbó el equipo con escrituras aún en la caché del núcleo. La entrada de las
# 17:22 de NOTA-PARA-LINUX.md se quedó a medias y no llegó al disco, y no había
# forma de saberlo: el motor daba la publicación por buena. De ahí el `sync` tras
# publicar y la comprobación de tamaño/última entrada antes de fiarse del canal.
comprobar_canal() {
    local fallos=0 f
    for f in "$COMUN"/NOTA-PARA-*.md "$COMUN"/AVISOS-dual-boot.md; do
        [ -f "$f" ] || continue
        if [ ! -s "$f" ]; then
            avisar "⚠️  $(basename "$f") está vacío: publicación incompleta"; fallos=1; continue
        fi
        # Un fichero de texto sano acaba en salto de línea; si no, se cortó a mitad.
        if [ "$(tail -c 1 "$f" 2>/dev/null | od -An -c | tr -d ' \n')" != '\n' ]; then
            avisar "⚠️  $(basename "$f") no acaba en salto de línea: puede estar truncado por un corte"; fallos=1
        fi
    done
    if [ -f "$COMUN/estado/MANIFEST.json" ]; then
        python3 -c 'import json,sys; json.load(open(sys.argv[1],encoding="utf-8"))' \
            "$COMUN/estado/MANIFEST.json" 2>/dev/null \
            || { avisar "⚠️  estado/MANIFEST.json no se puede leer: publicación incompleta"; fallos=1; }
    fi
    return "$fallos"
}

sincronizar_canal() {
    # `sync -f` vacía solo el sistema de ficheros del canal (syncfs); el `sync` global
    # arrastraría también los discos de datos y tarda mucho más.
    sync -f "$COMUN" 2>/dev/null || sync 2>/dev/null || true
    if comprobar_canal; then
        log "💾 Canal vaciado a disco y verificado (notas completas y manifiesto legible)"
    else
        avisar "⚠️  Canal vaciado, pero con avisos de integridad (ver arriba)"
    fi
    return 0
}

#==============================================================================
# EXPORT: publicar el estado de este sistema en la carpeta común
#==============================================================================
hacer_export() {
    [ "$ESCRIBIBLE" = "si" ] || { avisar "⚠️  El disco compartido está en solo lectura: no publico nada."; return 1; }

    # Modo rápido (hook por turno): salir si nada ha cambiado desde la última publicación
    if [ "$SOLO_SI_CAMBIA" = "si" ] && [ -f "$MARCA_PUBLICACION" ]; then
        if [ -z "$(find "$HERMES_HOME_DIR/state.db" "$HERMES_HOME_DIR/memories" "$HERMES_HOME_DIR/skills" \
                     "$HERMES_HOME_DIR/cron" "$HERMES_HOME_DIR/notas" "$HERMES_HOME_DIR/kanban.db" "$HERMES_HOME_DIR/SOUL.md" \
                     -newer "$MARCA_PUBLICACION" -print -quit 2>/dev/null)" ]; then
            return 0
        fi
    fi

    # Nunca pisar algo más nuevo del otro sistema sin haberlo integrado antes
    remoto_epoch="$(json_get "$COMUN/estado/MANIFEST.json" publicado_epoch)"
    remoto_host="$(json_get "$COMUN/estado/MANIFEST.json" host)"
    if [ -n "$remoto_epoch" ] && [ "$remoto_epoch" != "0" ] && [ "$remoto_epoch" -gt "${ULTIMO_IMPORT_EPOCH:-0}" ] && [ "$remoto_host" != "$HOST_ACTUAL" ]; then
        if [ "$SIN_IMPORT" = "si" ]; then
            morir "hay estado más nuevo de '$remoto_host' sin integrar. Ejecuta 'import' primero."
        fi
        avisar "ℹ️  Hay estado más reciente de '$remoto_host' sin integrar: lo importo antes de publicar."
        if ! hacer_import; then
            # No se puede integrar (Hermes está en uso aquí). Se publica igualmente para no
            # bloquear el esquema; el estado del otro sistema queda archivado en el historial.
            avisar "⚠️  No he podido integrar lo de '$remoto_host' (Hermes en uso). Publico igualmente;"
            avisar "    su copia queda guardada en el historial: 'hermes-dual-sync listar-historico'"
        fi
    fi

    log "📤 Publicando estado de $HOST_ACTUAL en $COMUN/estado/"
    # 1) Archivar en el historial lo que hubiera publicado el otro sistema
    if [ -f "$COMUN/estado/state.db" ] && [ -n "$remoto_epoch" ] && [ "$remoto_host" != "$HOST_ACTUAL" ]; then
        mkdir -p "$COMUN/historial/$remoto_host"
        gzip -c "$COMUN/estado/state.db" > "$COMUN/historial/$remoto_host/${remoto_epoch}-state.db.gz" 2>/dev/null || true
        ( cd "$COMUN/estado" && tar -czf "$COMUN/historial/$remoto_host/${remoto_epoch}-resto.tar.gz" \
            --exclude='state.db' . 2>/dev/null ) || true
    fi

    # 2) state.db: copia consistente (incluye el WAL)
    #    ⚠️ El `.backup` del CLI sqlite3 puede no arrastrar lo que está SOLO en el WAL, así que
    #    (a) se fuerza un checkpoint antes de copiar y (b) se comprueba que la copia publicada no
    #    lleve menos mensajes que la base viva; si lleva menos (o si el `mv` falla), se repite.
    #    13/10/2026: se publicaron copias 76 mensajes por detrás de la base viva y el otro sistema
    #    importó un estado incompleto; el aviso no se veía porque el MANIFEST se calcula sobre la
    #    copia publicada (quedaba coherente consigo misma).
    tmp="$COMUN/estado/state.db.tmp"
    intento=0
    while :; do
        intento=$((intento+1))
        sqlite3 "$HERMES_HOME_DIR/state.db" 'PRAGMA wal_checkpoint(TRUNCATE);' >/dev/null 2>&1 || true
        viva="$(sqlite3 "$HERMES_HOME_DIR/state.db" 'SELECT COUNT(*) FROM messages;' 2>/dev/null || echo 0)"
        rm -f "$tmp" "$tmp-wal" "$tmp-shm"
        sqlite3 "$HERMES_HOME_DIR/state.db" ".backup '$tmp'" || morir "no pude copiar state.db"
        copiados="$(sqlite3 "$tmp" 'SELECT COUNT(*) FROM messages;' 2>/dev/null || echo '')"
        [ -n "$copiados" ] && [ "$copiados" -ge "$viva" ] 2>/dev/null && break
        if [ "$intento" -ge 3 ]; then
            # 14/10/2026: antes, tras agotar los intentos, se publicaba igual y solo se avisaba; así
            # viajó un estado 2 mensajes corto (los del último turno) que nadie notó, porque el
            # MANIFEST se calcula sobre la propia copia y queda coherente consigo mismo. Mejor no
            # publicar que publicar incompleto: lo que ya hay publicado sigue siendo válido y el
            # import por fusión conserva lo de cada equipo.
            rm -f "$tmp"
            morir "la copia de state.db sale corta (${copiados:-?} mensajes frente a $viva de la base viva) tras $intento intentos: NO publico un estado incompleto"
        fi
        log "⚠️  la copia lleva ${copiados:-?} mensajes y la base viva $viva: repito la copia"
    done
    verifica="$(sqlite3 "$tmp" 'PRAGMA integrity_check;' 2>/dev/null | head -1)"
    # 13/10/2026: una copia salió con un indice desincronizado ("row N missing from index
    # idx_sessions_effective_activity") y paso la publicacion; al importarla, el lado Windows la
    # rechazaba entera ("la base importada no queda sana") y tenia que caer al import por fusion.
    # Los indices se reconstruyen sin tocar los datos: repararlo aqui evita publicar una copia que
    # el otro sistema no puede importar.
    case "$verifica" in
        *"missing from index"*|*"wrong # of entries in index"*|*"row "*)
            log "⚠️  la copia tiene un indice desincronizado ($verifica); reconstruyendo indices…"
            sqlite3 "$tmp" 'REINDEX;' 2>/dev/null || true
            verifica="$(sqlite3 "$tmp" 'PRAGMA integrity_check;' 2>/dev/null | head -1)"
            ;;
    esac
    if [ "$verifica" != "ok" ]; then
        # ultimo recurso documentado: VACUUM reconstruye el fichero entero sin perder datos
        sqlite3 "$tmp" 'VACUUM;' 2>/dev/null || true
        verifica="$(sqlite3 "$tmp" 'PRAGMA integrity_check;' 2>/dev/null | head -1)"
    fi
    [ "$verifica" = "ok" ] || { rm -f "$tmp"; morir "la copia de state.db no pasa integrity_check ($verifica)"; }
    mv -f "$tmp" "$COMUN/estado/state.db" || morir "no pude publicar la copia de state.db (¿ocupada o disco en solo lectura?)"
    publicados="$(sqlite3 "$COMUN/estado/state.db" 'SELECT COUNT(*) FROM messages;' 2>/dev/null || echo '')"
    if [ -n "$publicados" ] && [ "$publicados" -lt "${viva:-0}" ] 2>/dev/null; then
        avisar "⚠️  la copia publicada lleva $publicados mensajes y la base viva $viva: puede faltar contenido (revisa el WAL)"
    fi

    # 3) Árboles y ficheros sueltos
    for d in "${ARBOLES[@]}"; do
        if [ -d "$HERMES_HOME_DIR/$d" ]; then
            mkdir -p "$COMUN/estado/$d"
            rsync -rt --delete --no-perms --no-owner --no-group --modify-window=2 \
                  "${EXCL_ARBOLES[@]}" "$HERMES_HOME_DIR/$d/" "$COMUN/estado/$d/" || avisar "⚠️  rsync falló en $d"
        fi
    done
    for f in "${FICHEROS[@]}"; do
        [ -f "$HERMES_HOME_DIR/$f" ] && cp -f "$HERMES_HOME_DIR/$f" "$COMUN/estado/$f"
    done

    # 4) Semilla de configuración (SOLO a petición: `semilla` o --semilla)
    #    Lleva claves en claro (.env, auth.json): si se regenerase sola al faltar,
    #    borrarla no serviría de nada — volvería a los pocos minutos al disco
    #    compartido.  Igual que el motor de Windows (`-Accion semilla`).
    if [ "$CON_SEMILLA" = "si" ]; then
        mkdir -p "$COMUN/semilla"
        for f in config.yaml .env auth.json SOUL.md; do
            [ -f "$HERMES_HOME_DIR/$f" ] && cp -f "$HERMES_HOME_DIR/$f" "$COMUN/semilla/$f"
        done
        chmod 600 "$COMUN/semilla/.env" "$COMUN/semilla/auth.json" 2>/dev/null || true
        log "🔑 Semilla de configuración disponible en $COMUN/semilla (solo para el primer arranque en Windows)"
    fi

    # 6) Utilidades del lado Windows (la carpeta común queda autosuficiente)
    if [ -d "$HOME/Config/hermes/dual-boot/windows" ] && [ "$ESCRIBIBLE" = "si" ]; then
        rsync -au "$HOME/Config/hermes/dual-boot/windows/" "$COMUN/windows/" 2>/dev/null \
            && log "🪟 Scripts de Windows al día en $COMUN/windows"
    fi

    # 7) Manifiesto
    # Los recuentos del manifiesto se toman de la COPIA publicada, no de la base
    # viva: la viva puede llevar alguna sesión más (p. ej. una oculta y sin mensajes
    # creada entre la copia y el recuento) y entonces el otro equipo abortaba el
    # import (state.db remota tiene N sesiones y el manifiesto declara M). 10/10/2026.
    sesiones="$(sqlite3 "$COMUN/estado/state.db" 'SELECT COUNT(*) FROM sessions;' 2>/dev/null || echo 0)"
    mensajes="$(sqlite3 "$COMUN/estado/state.db" 'SELECT COUNT(*) FROM messages;' 2>/dev/null || echo 0)"
    sha="$(sha256sum "$COMUN/estado/state.db" | awk '{print $1}')"
    version="$(hermes --version 2>/dev/null | head -1 | sed 's/^Hermes Agent //; s/ .*//')"
    python3 - "$COMUN/estado/MANIFEST.json" "$HOST_ACTUAL" "$sesiones" "$mensajes" "$sha" "$version" "$HERMES_HOME_DIR" <<'PY'
import json,sys,os,datetime,socket
ruta, host, sesiones, mensajes, sha, version, home = sys.argv[1:8]
ahora = datetime.datetime.now(datetime.timezone.utc)
datos = {
    "protocolo": 1,
    "host": host,
    "hostname": socket.gethostname(),
    "plataforma": "Linux",
    "publicado_utc": ahora.strftime('%Y-%m-%dT%H:%M:%SZ'),
    "publicado_epoch": int(ahora.timestamp()),
    "hermes_version": version,
    "hermes_home": home,
    "sesiones": int(sesiones or 0),
    "mensajes": int(mensajes or 0),
    "sha256_state_db": sha,
    "contenido": {"arboles": ["sessions","memories","skills","cron","notas"], "ficheros": ["state.db","kanban.db","SOUL.md"]},
}
tmp = ruta + '.tmp'
with open(tmp, 'w', encoding='utf-8') as fh:
    json.dump(datos, fh, indent=2, ensure_ascii=False)
os.replace(tmp, ruta)
PY

    # 6) Podar historial por host (indicación de Antonio, 13/10/2026):
    #    - se conservan las RETENCION publicaciones más recientes;
    #    - NUNCA se borra nada con menos de DIAS_MIN_PODA días, aunque se pase del número;
    #    - se borra la publicación COMPLETA (state.* + resto.*): media copia no restaura nada
    #      (la versión anterior solo borraba los '*-state.db.gz' y dejaba los '-resto' huérfanos,
    #      de ahí que el historial creciera sin control);
    #    - la última publicación nunca se toca.
    #    El motor de Windows aplica la MISMA regla (sección equivalente del .ps1).
    limite=$(( $(date +%s) - DIAS_MIN_PODA * 86400 ))
    for h in $(ls -1 "$COMUN/historial" 2>/dev/null); do
        [ -d "$COMUN/historial/$h" ] || continue
        ls -1 "$COMUN/historial/$h" 2>/dev/null \
            | grep -oE '^[0-9]{9,}' | sort -unr | tail -n +$((RETENCION+1)) \
            | while read -r ep; do
                  [ "$ep" -lt "$limite" ] || continue     # reciente: no se toca
                  # -r: un 'resto' descomprimido es un DIRECTORIO y `rm -f` no lo borraría nunca
                  # (la publicación quedaría a medias para siempre). 14/10/2026.
                  rm -rf "$COMUN/historial/$h/$ep"-* 2>/dev/null || true
              done
    done

    log "✅ Publicado: $sesiones sesiones / $mensajes mensajes (sha256 ${sha:0:12}…)"
    sincronizar_canal
    touch "$MARCA_PUBLICACION" 2>/dev/null || true
}

#==============================================================================
# IMPORT: traer el estado del otro sistema
#==============================================================================
hacer_import() {
    local man="$COMUN/estado/MANIFEST.json"
    [ -f "$man" ] || { avisar "ℹ️  Aún no hay nada publicado por el otro sistema."; return 0; }

    # El canal puede llevar escrituras a medias de un corte del otro equipo (22/10/2026):
    # antes de fiarse se comprueban las notas y el manifiesto.  La base se valida más
    # abajo con sha256 + integrity_check, así que un aviso aquí no aborta el import.
    comprobar_canal || avisar "    (aviso: restos de un corte en el canal; sigo con lo que hay publicado)"

    local r_epoch r_host r_sha r_sesiones
    r_epoch="$(json_get "$man" publicado_epoch)"; r_host="$(json_get "$man" host)"
    r_sha="$(json_get "$man" sha256_state_db)";  r_sesiones="$(json_get "$man" sesiones)"
    [ -z "$r_epoch" ] && morir "el MANIFEST de la carpeta común está ilegible."

    if [ "$r_host" = "$HOST_ACTUAL" ]; then
        avisar "ℹ️  Lo publicado en la carpeta común lo publicó este mismo equipo ($HOST_ACTUAL): nada que importar."
        return 0
    fi
    if [ "$r_epoch" -le "${ULTIMO_IMPORT_EPOCH:-0}" ] && [ "$FORZAR" = "no" ]; then
        avisar "ℹ️  Sin novedades de '$r_host' (última importación: $(date -d "@${ULTIMO_IMPORT_EPOCH:-0}" '+%d/%m/%Y %H:%M'))."
        return 0
    fi

    # ¿Está la base de datos en uso por el gateway/CLI de aquí?
    if command -v lsof >/dev/null 2>&1 && [ -n "$(lsof -t "$HERMES_HOME_DIR/state.db" 2>/dev/null)" ]; then
        if [ "$REINICIAR_GATEWAY" = "si" ] && systemctl --user stop hermes-gateway.service 2>/dev/null; then
            sleep 2
            if [ -n "$(lsof -t "$HERMES_HOME_DIR/state.db" 2>/dev/null)" ]; then
                systemctl --user start hermes-gateway.service 2>/dev/null || true
                morir "state.db sigue en uso: cierra las sesiones de Hermes y reintenta."
            fi
        else
            avisar "⚠️  Hermes está usando state.db en este equipo. Cierra el gateway y las sesiones (o usa --reiniciar-gateway) y reintenta el import."
            [ "$ACCION" = "auto" ] && avisar "    (la publicación se omite para no pisar el estado del otro sistema)"
            return 1
        fi
    fi

    # Verificar el sha256 y la integridad de la BD remota ANTES de tocar nada
    if [ -n "$r_sha" ]; then
        sha_real="$(sha256sum "$COMUN/estado/state.db" | awk '{print $1}')"
        [ "$sha_real" = "$r_sha" ] || morir "la copia de state.db de la carpeta común está corrupta (sha256 no coincide). Import abortado."
    fi
    int="$(sqlite3 "$COMUN/estado/state.db" 'PRAGMA integrity_check;' 2>/dev/null | head -1)"
    [ "$int" = "ok" ] || morir "state.db remota ilegible o dañada (integrity_check: ${int:-sin respuesta}). Import abortado."
    ses_remotas="$(sqlite3 "$COMUN/estado/state.db" 'SELECT COUNT(*) FROM sessions;' 2>/dev/null || echo '')"
    if [ -z "$ses_remotas" ]; then
        morir "state.db remota ilegible (no tiene tabla de sesiones). Import abortado."
    elif [ -n "$r_sesiones" ] && [ "$r_sesiones" != "0" ] && [ "$ses_remotas" != "$r_sesiones" ]; then
        avisar "AVISO: la copia tiene $ses_remotas sesiones y el manifiesto declara $r_sesiones; el sha256 ya se comprueba aparte, sigo con el import."
    fi

    log "📥 Importando estado de '$r_host' publicado el $(date -d "@$r_epoch" '+%d/%m/%Y %H:%M') ($r_sesiones sesiones)"

    # Backup local por si hay que volver atrás
    mkdir -p "$BACKUPS_LOCALES/$r_epoch"
    sqlite3 "$HERMES_HOME_DIR/state.db" ".backup '$BACKUPS_LOCALES/$r_epoch/state.db'" 2>/dev/null || true
    for d in memories skills cron notas; do
        [ -d "$HERMES_HOME_DIR/$d" ] && rsync -rt --no-perms --no-owner --no-group --modify-window=2 "$HERMES_HOME_DIR/$d/" "$BACKUPS_LOCALES/$r_epoch/$d/" 2>/dev/null
    done
    [ -f "$HERMES_HOME_DIR/kanban.db" ] && cp -f "$HERMES_HOME_DIR/kanban.db" "$BACKUPS_LOCALES/$r_epoch/kanban.db" 2>/dev/null
    find "$BACKUPS_LOCALES" -maxdepth 1 -type d -mtime +"$DIAS_BACKUP_LOCAL" -exec rm -rf {} + 2>/dev/null || true

    # INTEGRAR, no sustituir (decisión de Antonio, 14/10/2026). El `cp -f` de antes borraba los
    # turnos escritos en este equipo que aún no habían viajado y no dejaba nada que fusionar
    # después: el fusionador del arranque solo podía traer lo del otro, nunca devolver lo perdido.
    # Ahora se fusiona con el script común (añade sesiones y mensajes que falten, quita duplicados
    # y cuadra el display_order). La base local no está en uso (comprobado arriba) y el backup
    # local previo ya está hecho. El copiado clásico queda solo como último recurso.
    FUSIONADOR="$COMUN/scripts/fusionar-mensajes.py"
    integrado="no"
    mensajes_local_previo="$(sqlite3 "$HERMES_HOME_DIR/state.db" 'SELECT COUNT(*) FROM messages;' 2>/dev/null || echo '')"
    if [ -f "$FUSIONADOR" ] && command -v python3 >/dev/null 2>&1; then
        log "🔀 Integrando el estado de '$r_host' en la base local (fusión, sin sustituirla)…"
        if python3 "$FUSIONADOR" --origen "$COMUN/estado/state.db" \
                --local "$HERMES_HOME_DIR/state.db" --aplicar --sin-orientacion >> "$LOG_FILE" 2>&1; then
            integrado="si"
            mensajes_tras="$(sqlite3 "$HERMES_HOME_DIR/state.db" 'SELECT COUNT(*) FROM messages;' 2>/dev/null || echo '')"
            log "🔀 Fusión hecha (base local: ${mensajes_tras:-?} mensajes)."
            if [ -n "$mensajes_local_previo" ] && [ -n "$mensajes_tras" ] && [ "$mensajes_tras" -lt "$mensajes_local_previo" ] 2>/dev/null; then
                avisar "⚠️  tras fusionar hay menos mensajes que antes ($mensajes_local_previo → $mensajes_tras): revisa $LOG_FILE"
            fi
        else
            avisar "⚠️  la fusión falló: uso el copiado clásico de state.db."
        fi
    fi
    if [ "$integrado" = "no" ]; then
        rm -f "$HERMES_HOME_DIR/state.db-wal" "$HERMES_HOME_DIR/state.db-shm"
        cp -f "$COMUN/estado/state.db" "$HERMES_HOME_DIR/state.db" || morir "no pude escribir state.db"
    fi
    chmod 600 "$HERMES_HOME_DIR/state.db" 2>/dev/null || true

    # Traer los árboles y ficheros sueltos
    for d in "${ARBOLES[@]}"; do
        if [ -d "$COMUN/estado/$d" ]; then
            mkdir -p "$HERMES_HOME_DIR/$d"
            rsync -rt --delete --no-perms --no-owner --no-group --modify-window=2 \
                  "$COMUN/estado/$d/" "$HERMES_HOME_DIR/$d/" || avisar "⚠️  rsync falló en $d"
        fi
    done
    [ -f "$COMUN/estado/kanban.db" ] && cp -f "$COMUN/estado/kanban.db" "$HERMES_HOME_DIR/kanban.db"

    # SOUL.md: es COMÚN y viaja (lleva la regla del SO, que tiene que cargarse en CADA sesión),
    # pero NO se pisa a ciegas: es el fichero de identidad de cada Hermes y pisarlo destruye
    # cualquier añadido local sin que nadie llegue a verlo. Decisión de Antonio, 14/10/2026 (opción A):
    # si difiere, se archiva el del otro y se avisa; el local se queda como está.
    if [ -f "$COMUN/estado/SOUL.md" ]; then
        if [ ! -f "$HERMES_HOME_DIR/SOUL.md" ]; then
            cp -f "$COMUN/estado/SOUL.md" "$HERMES_HOME_DIR/SOUL.md"
            log "🪞 SOUL.md recibido de '$r_host' (no había uno local)"
        elif ! diff -q <(tr -d '\r' < "$COMUN/estado/SOUL.md") <(tr -d '\r' < "$HERMES_HOME_DIR/SOUL.md") >/dev/null 2>&1; then
            cp -f "$COMUN/estado/SOUL.md" "$BACKUPS_LOCALES/$r_epoch/SOUL.md.de-$r_host" 2>/dev/null || true
            log "⚠️  SOUL.md: el de '$r_host' DIFIERE del local. NO lo piso."
            log "    Su versión queda en $BACKUPS_LOCALES/$r_epoch/SOUL.md.de-$r_host"
            log "    Regla: en SOUL.md solo reglas comunes y neutras; lo local, fuera de ahí."
        fi
    fi
    # NTFS no guarda el bit de ejecución: devolvérselo a los scripts de skills
    find "$HERMES_HOME_DIR/skills" -type f \( -name '*.sh' -o -name '*.py' \) -exec chmod u+x {} + 2>/dev/null || true

    guardar_local "$r_epoch"
    ULTIMO_IMPORT_EPOCH="$r_epoch"
    log "✅ Importado. Backup local previo en $BACKUPS_LOCALES/$r_epoch"

    if [ "$REINICIAR_GATEWAY" = "si" ] && systemctl --user is-enabled hermes-gateway.service >/dev/null 2>&1; then
        systemctl --user start hermes-gateway.service 2>/dev/null && log "🔄 Gateway reiniciado con el estado nuevo"
    fi
    return 0
}

#==============================================================================
# Estado / historial / restauración
#==============================================================================
mostrar_estado() {
    leer_local
    echo "── Carpeta común ─────────────────────────────────────────"
    echo "  Ruta        : $COMUN   ($([ "$ESCRIBIBLE" = "si" ] && echo 'escritura OK' || echo 'SOLO LECTURA'))"
    if [ -f "$COMUN/estado/MANIFEST.json" ]; then
        echo "  Publicado por: $(json_get "$COMUN/estado/MANIFEST.json" host) el $(date -d "@$(json_get "$COMUN/estado/MANIFEST.json" publicado_epoch)" '+%d/%m/%Y %H:%M')"
        echo "  Sesiones    : $(json_get "$COMUN/estado/MANIFEST.json" sesiones) · mensajes: $(json_get "$COMUN/estado/MANIFEST.json" mensajes)"
        echo "  Versión     : $(json_get "$COMUN/estado/MANIFEST.json" hermes_version)"
    else
        echo "  Publicado por: (nada publicado todavía)"
    fi
    echo "── Este equipo ($HOST_ACTUAL) ────────────────────────────"
    echo "  Última importación: $([ "${ULTIMO_IMPORT_EPOCH:-0}" -gt 0 ] && date -d "@$ULTIMO_IMPORT_EPOCH" '+%d/%m/%Y %H:%M' || echo 'nunca')"
    echo "  Sesiones locales  : $(sqlite3 "$HERMES_HOME_DIR/state.db" 'SELECT COUNT(*) FROM sessions;' 2>/dev/null || echo '?')"
    echo "  Semilla           : $([ -f "$COMUN/semilla/config.yaml" ] && echo 'disponible en la carpeta común (borrar si ya está aplicada: lleva claves)' || echo 'sin generar (solo con: semilla)')"
    if [ -d "$COMUN/historial" ]; then
        echo "  Historial         : $(find "$COMUN/historial" -name '*-state.db.gz' 2>/dev/null | wc -l) copias"
    fi
    echo "  Últimas líneas del log:"
    tail -5 "$LOG_FILE" 2>/dev/null | sed 's/^/    /'
}

listar_historico() {
    [ -d "$COMUN/historial" ] || { echo "Sin historial."; return 0; }
    for h in "$COMUN/historial"/*/; do
        [ -d "$h" ] || continue
        for f in "$h"*-state.db.gz; do
            [ -f "$f" ] || continue
            e="$(basename "$f" | cut -d- -f1)"
            resto=""; [ -f "$h${e}-resto.tar.gz" ] && resto="+ resto"
            printf '%s  %s  %s  %s\n' "$(basename "$h")" "$(date -d "@$e" '+%d/%m/%Y %H:%M')" "$(du -h "$f" | cut -f1)" "$resto"
        done
    done | sort -k1,1 -k2,2
}

restaurar_historico() {  # restaurar <host> <epoch>
    local host="$1" epoch="$2" src="$COMUN/historial/$1/${2}-state.db.gz" dest
    [ -f "$src" ] || morir "no encuentro $src"
    dest="$BACKUPS_LOCALES/restaurado-$epoch"
    mkdir -p "$dest"
    gunzip -c "$src" > "$dest/state.db"
    sqlite3 "$dest/state.db" 'PRAGMA integrity_check;' | head -1 | grep -q '^ok$' || morir "la copia restaurada no es válida"
    echo "Copia extraída en $dest/state.db (con Hermes cerrado: cp $dest/state.db $HERMES_HOME_DIR/state.db)"
}

#==============================================================================
# Main
#==============================================================================
while [ $# -gt 0 ]; do
    case "$1" in
        auto|import|export|estado|semilla|listar-historico) ACCION="${ACCION:-$1}"; [ "$1" = "semilla" ] && CON_SEMILLA="si" ;;
        restaurar) ACCION="restaurar"; shift; HOST_REST="$1"; shift; EPOCH_REST="$1" ;;
        --quiet) QUIET="si" ;;
        --forzar) FORZAR="si" ;;
        --solo-si-cambia) SOLO_SI_CAMBIA="si" ;;
        --comun) shift; COMUN_FORZADO="${1:-}" ;;
        --semilla) CON_SEMILLA="si" ;;
        --reiniciar-gateway) REINICIAR_GATEWAY="si" ;;
        --sin-import) SIN_IMPORT="si" ;;
        -h|--help|ayuda) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) morir "opción desconocida: $1" ;;
    esac
    shift
done
[ -n "$ACCION" ] || { sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

command -v python3 >/dev/null 2>&1 || morir "hace falta python3"
command -v sqlite3 >/dev/null 2>&1 || morir "hace falta sqlite3"

# Un solo proceso a la vez
mkdir -p "$ESTADO_LOCAL_DIR" || morir "no puedo crear $ESTADO_LOCAL_DIR"
if command -v flock >/dev/null 2>&1; then
    exec 8>"$LOCK_FILE"
    flock -n 8 || { avisar "ℹ️  Ya hay una sincronización en curso."; exit 0; }
fi

preparar_comun
leer_local

case "$ACCION" in
    auto)   hacer_import; hacer_export ;;
    import) hacer_import ;;
    export) hacer_export ;;
    estado) mostrar_estado ;;
    semilla) hacer_export ;;
    listar-historico) listar_historico ;;
    restaurar) restaurar_historico "$HOST_REST" "$EPOCH_REST" ;;
esac
