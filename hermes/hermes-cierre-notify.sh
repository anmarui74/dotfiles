#!/usr/bin/env bash
# hermes-cierre-notify.sh — aviso por Telegram cuando el gateway de Hermes se cierra en Linux.
#
# Hermes no tiene evento de cierre (sus hooks son gateway:startup, session:* y agent:*), así que
# este vigilante observa la PRESENCIA del gateway desde fuera. Equivalente Linux de
# dual-boot/windows/hermes-cierre-notify.ps1 (mismo patrón, mismas decisiones).
#
# Reglas, las mismas que el vigilante de Windows (aprendidas a base de fallos):
#   - Se vigila «hay gateway / no hay gateway», nunca un PID concreto: un reinicio con PID nuevo
#     se confundiría con un cierre y avisaría en falso.
#   - Ventana de gracia (30 s por defecto): si el gateway vuelve a aparecer, era un reinicio
#     (hermes update, /restart) y NO se avisa.
#   - Escribe en el log en cuanto arranca. Sin esa línea, «no llegó el aviso» es indistinguible de
#     «el vigilante no se ejecutó».
#   - El apagado o reinicio del equipo NO lo avisa este script (systemd nos para antes de la
#     ventana de gracia): lo avisa hermes-cierre-apagado.service.
#
# Lo lanza hermes-cierre-notify.service con Restart=always: tras avisar de un cierre se rearma solo.
#
# Prueba del camino «el gateway nunca aparece» (sin tocar el gateway real):
#   DRY_RUN=1 CIERRE_PATRON=zzz CIERRE_UNIDAD=hermes-no-existe.service \
#     CIERRE_SONDEO=1 CIERRE_GRACIA=2 CIERRE_ESPERA=3 ~/.local/bin/hermes-cierre-notify.sh
# Prueba del ciclo completo con un gateway falso que muere (manda mensaje etiquetado PRUEBA):
#   bash -c 'exec -a "gateway run (falso)" sleep 6' &
#   CIERRE_PATRON='gateway run (falso)' CIERRE_SONDEO=1 CIERRE_GRACIA=3 CIERRE_PRUEBA=1 \
#     ~/.local/bin/hermes-cierre-notify.sh
set -uo pipefail

HERMES_HOME_DIR="${HERMES_HOME:-$HOME/.hermes}"
ENV_FILE="$HERMES_HOME_DIR/.env"
STATE_DIR="$HERMES_HOME_DIR/state"
LOG_FILE="$HERMES_HOME_DIR/logs/cierre-notify.log"
UNIDAD="${CIERRE_UNIDAD:-hermes-gateway.service}"
# Patrón de línea de comandos del gateway. Vacío = no mirar procesos, solo el estado del servicio.
PATRON="${CIERRE_PATRON-gateway run}"
SONDEO="${CIERRE_SONDEO:-5}"
GRACIA="${CIERRE_GRACIA:-30}"
ESPERA_MAX="${CIERRE_ESPERA:-21600}"   # 6 h esperando a que aparezca el gateway
DRY_RUN="${DRY_RUN:-0}"
PRUEBA="${CIERRE_PRUEBA:-0}"

log() {
  printf '%s %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$*" >>"$LOG_FILE" 2>/dev/null \
    || printf '%s %s\n' "$(date +'%H:%M:%S')" "$*"
}
mkdir -p "$(dirname "$LOG_FILE")" "$STATE_DIR" 2>/dev/null || true

# --- Presencia del gateway ---------------------------------------------------
hay_gateway() {
  local st
  # 1) Presencia real del proceso, por LÍNEA DE COMANDOS y sin filtrar por nombre de ejecutable:
  #    filtrar por nombre es justo lo que dejó al vigilante de Windows ciego una temporada.
  if [ -n "$PATRON" ] && pgrep -af -- "$PATRON" 2>/dev/null \
       | grep -v -e 'hermes-cierre' -e 'pgrep -af' | grep -q .; then
    return 0
  fi
  # 2) Estado del servicio: cubre el arranque (aún sin proceso visible) y las carreras.
  st=$(timeout 5 systemctl --user show -p ActiveState --value "$UNIDAD" 2>/dev/null)
  case "$st" in
    active|activating|reloading) return 0 ;;
  esac
  return 1
}

# --- Credenciales ------------------------------------------------------------
_strip() {
  tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' \
                  -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}
TOKEN=$(grep -m1 -E '^TELEGRAM_BOT_TOKEN=' "$ENV_FILE" 2>/dev/null | cut -d= -f2- | _strip)
CHAT_ID=$(grep -m1 -E '^TELEGRAM_HOME_CHANNEL=' "$ENV_FILE" 2>/dev/null | cut -d= -f2- | _strip)

# --- Envío -------------------------------------------------------------------
# El texto va dentro de un valor entrecomillado del config de curl (-K -): hay que escapar
# backslash, comillas y saltos de línea, o curl lee el resto del mensaje como opciones suyas.
# El token viaja por stdin para que no aparezca en argv ni en `ps`.
_send() {
  local text="$1" attempt code body mid esc
  if [ -z "$TOKEN" ] || [ -z "$CHAT_ID" ]; then
    log "ERROR: faltan TELEGRAM_BOT_TOKEN o TELEGRAM_HOME_CHANNEL en $ENV_FILE"
    return 1
  fi
  if [ "$DRY_RUN" = "1" ]; then
    log "[dry-run] no se envía: $text"
    return 0
  fi
  esc=${text//\\/\\\\}
  esc=${esc//\"/\\\"}
  esc=${esc//$'\n'/\\n}
  for attempt in 1 2 3; do
    body=$(curl -sS --max-time 15 -K - -w '__HTTP__%{http_code}' <<EOF
url = "https://api.telegram.org/bot${TOKEN}/sendMessage"
data-urlencode = "chat_id=${CHAT_ID}"
data-urlencode = "text=${esc}"
EOF
) || body=""
    code="${body##*__HTTP__}"
    body="${body%__HTTP__*}"
    # Telegram puede contestar 200 con ok:false: hay que mirar el cuerpo, no solo el código.
    if printf '%s' "$body" | grep -qE '"ok"[[:space:]]*:[[:space:]]*true'; then
      mid=$(printf '%s' "$body" | sed -n 's/.*"message_id":[[:space:]]*\([0-9]*\).*/\1/p')
      log "mensaje enviado a telegram:$CHAT_ID (http $code, message_id=${mid:-?})"
      return 0
    fi
    log "intento $attempt fallido (http ${code:-sin respuesta}): $(printf '%s' "$body" | head -c 200)"
    [ "$attempt" -lt 3 ] && sleep 3
  done
  return 1
}

log "vigilante iniciado (pid $$); sondeo ${SONDEO}s, gracia ${GRACIA}s, tope ${ESPERA_MAX}s, unidad ${UNIDAD}"

# --- Fase 1: esperar a que aparezca el gateway -------------------------------
inicio=$(date +%s)
limite=$((inicio + ESPERA_MAX))
visto=0
ultimo_aviso=$inicio
while :; do
  if hay_gateway; then
    [ "$visto" = 1 ] || log "gateway detectado ($UNIDAD); vigilando su cierre"
    visto=1
    sleep "$SONDEO"
    continue
  fi
  if [ "$visto" = 1 ]; then
    break
  fi
  ahora=$(date +%s)
  if [ $((ahora - ultimo_aviso)) -ge 600 ]; then
    log "todavía no hay gateway; sigo esperando"
    ultimo_aviso=$ahora
  fi
  if [ "$ahora" -ge "$limite" ]; then
    log "no apareció ningún gateway en ${ESPERA_MAX}s; salgo sin avisar"
    exit 0
  fi
  sleep "$SONDEO"
done

# --- Fase 2: ventana de gracia (reinicio frente a cierre) ---------------------
log "gateway ausente; ventana de gracia de ${GRACIA}s para distinguir reinicio de cierre"
fin=$(($(date +%s) + GRACIA))
while [ "$(date +%s)" -lt "$fin" ]; do
  sleep 2
  if hay_gateway; then
    log "gateway de nuevo en marcha: era un reinicio, no aviso"
    exit 0
  fi
done

# --- Fase 3: avisar ----------------------------------------------------------
# Si el aviso de apagado acaba de salir (lo deja hermes-cierre-apagado.sh), no duplicar.
marca="$STATE_DIR/cierre-aviso.ts"
if [ -f "$marca" ]; then
  edad=$(( $(date +%s) - $(stat -c %Y "$marca" 2>/dev/null || echo 0) ))
  if [ "$edad" -lt 300 ]; then
    log "el aviso de apagado ya se envió hace ${edad}s; no duplico"
    exit 0
  fi
fi

hora=$(date +%H:%M)
prefijo=""
[ "$PRUEBA" = "1" ] && prefijo="PRUEBA (no es un apagado real): "
texto="🔌 ${prefijo}Hermes se ha cerrado en Linux (hora $hora). No te contestaré hasta que vuelva a arrancar."
log "cierre confirmado tras ${GRACIA}s sin gateway"
if _send "$texto"; then
  log "aviso de cierre entregado"
  exit 0
fi
log "ERROR: no pude entregar el aviso de cierre"
exit 1
