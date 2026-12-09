#!/usr/bin/env bash
# hermes-cierre-apagado.sh — aviso por Telegram de que Hermes se va con el equipo (Linux).
#
# Lo lanza el ExecStop de hermes-cierre-apagado.service: esa unidad está activa toda la sesión y el
# user manager la para (como a todas) al apagar, reiniciar o cerrar sesión. Hace falta porque el
# vigilante (hermes-cierre-notify.sh) necesita 30 s de ventana de gracia y durante el apagado
# systemd lo para mucho antes: sin esto, un apagado real no avisaría nunca. Equivale a la ventana
# WM_QUERYENDSESSION del vigilante de Windows.
#
# Reglas:
#   - Solo avisa si de verdad se está parando el equipo: si en la cola de trabajos del user manager
#     no hay ningún shutdown.target, es una parada a mano de la unidad y calla.
#   - Un solo mensaje por arranque del equipo (marca con el boot_id), o cada parada del user
#     manager repetiría el aviso.
#   - No se arranca nada: systemd ya tiene este script cargado y en ejecución.
#   - Presupuesto corto: no puede retrasar el apagado. 2 intentos, 5 s cada uno como mucho.
#   - Deja state/cierre-aviso.ts para que el vigilante no mande un segundo «se ha cerrado».
#
# Prueba sin apagar (manda el mensaje pero ETIQUETADO, y no consume la marca del arranque):
#   touch ~/.hermes/state/cierre-prueba
#   systemctl --user start hermes-cierre-apagado.service
#   tail -5 ~/.hermes/logs/cierre-notify.log ; rm ~/.hermes/state/cierre-prueba
set -uo pipefail

HERMES_HOME_DIR="${HERMES_HOME:-$HOME/.hermes}"
ENV_FILE="$HERMES_HOME_DIR/.env"
STATE_DIR="$HERMES_HOME_DIR/state"
LOG_FILE="$HERMES_HOME_DIR/logs/cierre-notify.log"
UNIDAD="${CIERRE_UNIDAD:-hermes-gateway.service}"
PATRON="${CIERRE_PATRON-gateway run}"
DRY_RUN="${DRY_RUN:-0}"
MARCA="$STATE_DIR/cierre-apagado.done"

log() {
  printf '%s %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$*" >>"$LOG_FILE" 2>/dev/null \
    || printf '%s %s\n' "$(date +'%H:%M:%S')" "$*"
}
mkdir -p "$(dirname "$LOG_FILE")" "$STATE_DIR" 2>/dev/null || true

# Modo prueba: variable de entorno o fichero marcador (para poder probarlo a través de systemd,
# que no hereda el entorno del terminal).
PRUEBA="${CIERRE_PRUEBA:-0}"
[ -e "$STATE_DIR/cierre-prueba" ] && PRUEBA=1

boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || echo desconocido)
if [ "$PRUEBA" != "1" ] && [ -f "$MARCA" ] && [ "$(cat "$MARCA" 2>/dev/null)" = "$boot_id" ]; then
  log "aviso de apagado ya enviado en este arranque; no repito"
  exit 0
fi

# ¿Se está parando el equipo? Al apagar, el user manager encola un trabajo de shutdown.target y
# este ExecStop corre ANTES de que se ejecute (Before=shutdown.target), así que el trabajo está en
# la cola. Si la consulta no responde, se asume apagado: es el caso que importa.
es_apagado() {
  local trabajos
  trabajos=$(timeout 3 systemctl --user list-jobs --no-legend --no-pager 2>/dev/null) || return 0
  [ -z "$trabajos" ] && return 0
  printf '%s\n' "$trabajos" | grep -q 'shutdown.target' && return 0
  return 1
}
if [ "$PRUEBA" != "1" ] && ! es_apagado; then
  log "parada a mano de la unidad (no hay shutdown.target en la cola); no aviso"
  exit 0
fi

hay_gateway() {
  local st
  if [ -n "$PATRON" ] && pgrep -af -- "$PATRON" 2>/dev/null \
       | grep -v -e 'hermes-cierre' -e 'pgrep -af' | grep -q .; then
    return 0
  fi
  st=$(timeout 3 systemctl --user show -p ActiveState --value "$UNIDAD" 2>/dev/null)
  case "$st" in
    active|activating|reloading) return 0 ;;
  esac
  return 1
}

_strip() {
  tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' \
                  -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}
TOKEN=$(grep -m1 -E '^TELEGRAM_BOT_TOKEN=' "$ENV_FILE" 2>/dev/null | cut -d= -f2- | _strip)
CHAT_ID=$(grep -m1 -E '^TELEGRAM_HOME_CHANNEL=' "$ENV_FILE" 2>/dev/null | cut -d= -f2- | _strip)

hora=$(date +%H:%M)
prefijo=""
[ "$PRUEBA" = "1" ] && prefijo="PRUEBA (no es un apagado real): "
texto="🔌 ${prefijo}Se está apagando o reiniciando el equipo (hora $hora). Hermes se cierra ahora; no te contestaré hasta que vuelva a arrancar."

# Contexto para el diagnóstico: quien mire el log tiene que saber si el gateway seguía vivo.
if hay_gateway; then
  log "parada del user manager (apagado, reinicio o cierre de sesión); gateway vivo"
else
  log "parada del user manager (apagado, reinicio o cierre de sesión); el gateway ya no está"
fi

if [ -z "$TOKEN" ] || [ -z "$CHAT_ID" ]; then
  log "ERROR: faltan TELEGRAM_BOT_TOKEN o TELEGRAM_HOME_CHANNEL en $ENV_FILE"
  exit 1
fi

if [ "$DRY_RUN" = "1" ]; then
  log "[dry-run] no se envía: $texto"
  exit 0
fi

# Escapado para el config de curl (-K -): backslash, comillas y saltos de línea.
esc=${texto//\\/\\\\}
esc=${esc//\"/\\\"}
esc=${esc//$'\n'/\\n}
entregado=0
for attempt in 1 2; do
  body=$(curl -sS --max-time 5 -K - -w '__HTTP__%{http_code}' <<EOF
url = "https://api.telegram.org/bot${TOKEN}/sendMessage"
data-urlencode = "chat_id=${CHAT_ID}"
data-urlencode = "text=${esc}"
EOF
) || body=""
  code="${body##*__HTTP__}"
  body="${body%__HTTP__*}"
  if printf '%s' "$body" | grep -qE '"ok"[[:space:]]*:[[:space:]]*true'; then
    mid=$(printf '%s' "$body" | sed -n 's/.*"message_id":[[:space:]]*\([0-9]*\).*/\1/p')
    log "aviso de apagado entregado (http $code, message_id=${mid:-?})"
    entregado=1
    break
  fi
  log "intento $attempt fallido (http ${code:-sin respuesta}): $(printf '%s' "$body" | head -c 200)"
  [ "$attempt" -lt 2 ] && sleep 1
done

# Marcas: la del arranque solo se consume en un apagado real (una prueba no debe dejar mudo el
# apagado de esta misma sesión); la de «aviso reciente» la usa el vigilante para no duplicar.
if [ "$PRUEBA" != "1" ]; then
  printf '%s' "$boot_id" >"$MARCA" 2>/dev/null || true
fi
touch "$STATE_DIR/cierre-aviso.ts" 2>/dev/null || true

[ "$entregado" = "1" ] || exit 1
exit 0
