#!/usr/bin/env bash
# Avisa por Telegram cuando el gateway de Hermes está listo tras un arranque, e incluye:
#   - si hay actualización disponible (`hermes update --check`, solo lectura),
#   - qué ha dejado Windows en el canal del dual boot (última importación, notas nuevas y
#     encargos pendientes),
#   - el veredicto del dual boot (solo si hay algo que mirar),
#   - el parche Ctrl+Q del CLI (solo si NO está aplicado),
#   - el import de arranque (si el estado publicado por el otro sistema se integró aquí).
# Lanza hermes-ready-notify.service (oneshot) al iniciar el user manager (login/arranque).
# Prueba sin esperar un arranque: DRY_RUN=1 HERMES_READY_FORZAR=1 ./hermes-ready-notify.sh
set -uo pipefail

HERMES_HOME="${HERMES_HOME:-$HOME/.hermes}"
ENV_FILE="$HERMES_HOME/.env"
LOG_FILE="$HERMES_HOME/logs/gateway.log"
UNIT="hermes-gateway.service"
TIMEOUT="${HERMES_READY_TIMEOUT:-180}"
DRY_RUN="${DRY_RUN:-0}"
# Modo prueba: compone y (con DRY_RUN=0) envía el aviso aunque el gateway ya estuviera listo
# al empezar, y sin dejarse cortar por el marcador de reinicio nativo de Hermes.
FORZAR="${HERMES_READY_FORZAR:-0}"
# Disco compartido del dual boot y registro de arranque para el agente.
COMUN="${HERMES_COMUN:-/mnt/seagate/HermesSync}"
LOG_ARRANQUE="${HERMES_LOG_ARRANQUE:-$HOME/Config/hermes/logs/arranque-linux.log}"
# Cuánto se espera a que el disco compartido esté montado antes de dar el aviso por bueno.
ESPERA_COMUN="${HERMES_COMUN_ESPERA:-60}"

log() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*"; }

# --- Credenciales ---------------------------------------------------------
_strip() {
  tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' \
                  -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}
TOKEN=$(grep -m1 -E '^TELEGRAM_BOT_TOKEN=' "$ENV_FILE" 2>/dev/null | cut -d= -f2- | _strip)
CHAT_ID=$(grep -m1 -E '^TELEGRAM_HOME_CHANNEL=' "$ENV_FILE" 2>/dev/null | cut -d= -f2- | _strip)

if [ -z "$TOKEN" ] || [ -z "$CHAT_ID" ]; then
  log "ERROR: faltan TELEGRAM_BOT_TOKEN o TELEGRAM_HOME_CHANNEL en $ENV_FILE"
  exit 1
fi

# --- Marcador de reinicio planificado -------------------------------------
# Este script solo se ejecuta al iniciar el user manager (login / arranque del equipo), así que
# cuando corre, el mensaje completo es SIEMPRE el bueno. El «Gateway online» corto del propio
# gateway está desactivado en la config (platforms.telegram.gateway_restart_notification: false)
# justo para que no llegue ese mensaje escueto en lugar de este. Si algún día se reactiva, hay
# que devolver aquí el antiguo `exit 0` cuando exista marcador, o llegarán dos mensajes.
for marker in "$HERMES_HOME/.restart_pending.json" "$HERMES_HOME/.restart_notify.json"; do
  [ -e "$marker" ] || continue
  log "marcador de reinicio presente ($marker): el aviso nativo está desactivado, este mensaje es el único"
done

# --- Envio ----------------------------------------------------------------
_send() {
  local text="$1" attempt code body mid esc
  if [ "$DRY_RUN" = "1" ]; then
    log "[dry-run] no se envia: $text"
    return 0
  fi
  # El texto va dentro de un valor entrecomillado del config de curl (-K -): hay que
  # escapar backslash, comillas y los saltos de línea (\n). Sin esto, curl lee las
  # líneas siguientes del mensaje como opciones suyas y aborta
  # ("config file option '🔄' is unknown").
  esc=${text//\\/\\\\}
  esc=${esc//\"/\\\"}
  esc=${esc//$'\n'/\\n}
  for attempt in 1 2 3; do
    # El token va por stdin (-K -) para que no aparezca en argv/ps.
    body=$(curl -sS --max-time 20 -K - -w '__HTTP__%{http_code}' <<EOF
url = "https://api.telegram.org/bot${TOKEN}/sendMessage"
data-urlencode = "chat_id=${CHAT_ID}"
data-urlencode = "text=${esc}"
EOF
) || body=""
    code="${body##*__HTTP__}"
    body="${body%__HTTP__*}"
    # Telegram puede contestar 200 con ok:false: hay que mirar el cuerpo, no solo el codigo.
    if printf '%s' "$body" | grep -qE '"ok"[[:space:]]*:[[:space:]]*true'; then
      mid=$(printf '%s' "$body" | sed -n 's/.*"message_id":[[:space:]]*\([0-9]*\).*/\1/p')
      log "mensaje enviado a telegram:$CHAT_ID (http $code, message_id=${mid:-?})"
      return 0
    fi
    log "intento $attempt fallido (http ${code:-sin respuesta}): $(printf '%s' "$body" | head -c 200)"
    [ "$attempt" -lt 3 ] && sleep 2
  done
  return 1
}

# --- Espera a que haya red/DNS --------------------------------------------
# Al arrancar, el script puede adelantarse a la red: sin resolución de nombres
# `hermes update --check` falla y el aviso salía con "no he podido comprobar
# si hay actualización". Espera activa acotada (máx. 45 s).
for _ in $(seq 1 15); do
  if getent hosts api.telegram.org >/dev/null 2>&1 || getent hosts github.com >/dev/null 2>&1; then
    break
  fi
  sleep 3
done

# --- Comprobación de actualización (una vez por arranque) ------------------
# `hermes update --check` es de solo lectura: hace un git fetch y no toca nada.
hermes_bin=$(command -v hermes 2>/dev/null || true)
[ -n "$hermes_bin" ] || hermes_bin="$HERMES_HOME/hermes-agent/.hermes/bin/hermes"
update_line="⚠️ no he podido comprobar si hay actualización"
canal=""
if [ -x "$hermes_bin" ]; then
  chk=$(timeout 150 "$hermes_bin" update --check 2>&1 || true)
  canal=$(printf '%s\n' "$chk" | sed -n 's/.*Update channel: *//p' | tail -1)
  # Los textos de `update --check` cambian entre versiones: hay que reconocer TODOS los
  # veredictos. Un canal fijado a release (stable) imprime «Selected release available»
  # cuando SÍ hay actualización; si no se reconoce, cae en ⚠️ y miente diciendo que no se
  # pudo comprobar (falso negativo visto el 11 y el 12/10/2026).
  case "$chk" in
    *"No newer release"*|*"Up to date with"*|*"Already up to date"*|*"up to date"*)
      update_line="✅ al día${canal:+ (canal $canal)}" ;;
    *"Selected release available"*|*"Update available"*|*"behind"*)
      detalle=$(printf '%s\n' "$chk" \
        | grep -m1 -E 'Selected release available|Update available|behind' \
        | sed -e 's/^[[:space:]]*//' -e 's/^[^[:alnum:]]*//' \
              -e 's/^Selected release available: *//' -e 's/^Update available: *//' \
              -e 's/\.$//')
      update_line="⬆️ HAY ACTUALIZACIÓN — ${detalle:-ver «hermes update --check»}" ;;
    *)
      update_line="⚠️ no he podido comprobar si hay actualización" ;;
  esac
  # Salida cruda al journal: si vuelve a salir ⚠️, se ve el motivo sin adivinar.
  log "update --check: $(printf '%s' "$chk" | tr '\n' '|' | head -c 300)"
fi

# --- Disco compartido: espera a que termine de montarse --------------------
# El 13/12/2026, al arrancar, el automontaje de /mnt/seagate se rindió (el NTFS llegó con la
# marca de sucio) y este aviso salió con «no encuentro la carpeta compartida» y el import en
# código 3, como si el disco no existiera. Ahora se espera hasta ESPERA_COMUN s tocando la ruta,
# que es lo que dispara el automontaje. No se monta por nuestra cuenta: hace falta root y, si el
# volumen viene sucio, montarlo a mano es cómo se corrompe el estado compartido de los dos sistemas.
_diagnostico_comun() {
  local base estado unidad cuando pistas=""
  case "$COMUN" in
    */HermesSync) base="${COMUN%/HermesSync}" ;;
    *) return 0 ;;
  esac
  if ! findmnt -rn -M "$base" >/dev/null 2>&1; then
    pistas="$base no está montado"
    unidad=$(systemd-escape -p --suffix=automount "$base")
    if [ "$(systemctl show -p LoadState --value "$unidad" 2>/dev/null)" = "loaded" ]; then
      estado=$(systemctl show -p ActiveState --value "$unidad" 2>/dev/null)
      [ -n "$estado" ] && [ "$estado" != "active" ] && pistas="$pistas; automontaje $estado"
    fi
    cuando=$(journalctl -k -b --no-pager -n 1 -o short-iso -g "volume is dirty" 2>/dev/null \
      | sed -n 's/.*T\([0-9][0-9]:[0-9][0-9]\).*/\1/p')
    [ -n "$cuando" ] && pistas="$pistas; NTFS sucio según el journal ($cuando)"
  fi
  printf '%s' "$pistas"
}

espera_comun=0
while [ ! -d "$COMUN" ] && [ "$espera_comun" -lt "$ESPERA_COMUN" ]; do
  sleep 5
  espera_comun=$((espera_comun + 5))
done
if [ -d "$COMUN" ] && [ "$espera_comun" -gt 0 ]; then
  log "el disco compartido apareció a los ${espera_comun}s de esperar"
elif [ ! -d "$COMUN" ]; then
  log "el disco compartido sigue sin aparecer tras ${ESPERA_COMUN}s: $(_diagnostico_comun)"
fi

# --- Canal del dual boot: qué ha dejado Windows ---------------------------
dual_line="⚠️ no encuentro el disco compartido ($COMUN)"
if [ ! -d "$COMUN" ]; then
  diag_comun=$(_diagnostico_comun)
  [ -n "$diag_comun" ] && dual_line="⚠️ no encuentro el disco compartido ($COMUN — $diag_comun)"
fi
if [ -d "$COMUN" ]; then
  imp=$(sed -n 's/.*"ultimo_import_utc": *"\([^"]*\)".*/\1/p' "$HERMES_HOME/.dual-sync/estado.json" 2>/dev/null | head -1)
  [ -n "$imp" ] || imp="desconocida"
  marca="$HERMES_HOME/state/arranque-nota.size"
  nota="$COMUN/NOTA-PARA-LINUX.md"
  nota_txt="sin novedades en NOTA-PARA-LINUX.md"
  if [ -f "$nota" ]; then
    size=$(stat -c%s "$nota" 2>/dev/null || echo 0)
    prev=$(cat "$marca" 2>/dev/null || echo "")
    if [ "$size" != "$prev" ]; then
      ult=$(grep '^## ' "$nota" 2>/dev/null | tail -1 | sed 's/^## *//' | tr -d '\r')
      nota_txt="📨 NOTA NUEVA de Windows — ${ult:0:90}"
      mkdir -p "$(dirname "$marca")" 2>/dev/null || true
      printf '%s' "$size" > "$marca" 2>/dev/null || true
    fi
  fi
  # Encargos que el otro sistema haya dejado y no estén marcados como hechos.
  pend=0
  for f in "$COMUN"/linux/encargos/*.sh; do
    [ -e "$f" ] || continue
    b=$(basename "$f")
    grep -q "\"$b\"" "$HERMES_HOME/state/encargos-hechos.json" 2>/dev/null || pend=$((pend + 1))
  done
  dual_line="última importación: ${imp} · ${nota_txt} · encargos pendientes de Windows: ${pend}"
fi

# --- Veredicto del dual boot ------------------------------------------------
# Le pregunta a orientar.py --veredicto (disco, integración, publicación, perfil). Si todo está
# bien NO se dice nada en Telegram: el aviso solo aparece cuando hay algo que mirar. Todo queda
# igualmente en el registro de arranque.
veredicto_line=""
orientar="$COMUN/scripts/orientar.py"
if [ -f "$orientar" ]; then
  # El timer de publicacion (hermes-dual-sync.timer) arranca con OnBootSec=3min **desde el
  # arranque**, no desde que empieza este aviso, y el motor tarda unos segundos en publicar: tras
  # pasar la noche apagado el aviso llega ANTES de que exista la publicacion de esta sesion y lee
  # la de ayer (asi salieron "806 min" y "588 min sin publicar" sin ningun fallo: 588 min = el
  # hueco nocturno). Se reintenta hasta 240 s, que cubre los 3 min de OnBootSec mas la ejecucion
  # del motor con margen; solo si sigue avisando se manda la linea.
  espera=0
  while [ "$espera" -lt 240 ]; do
    v=$(timeout 60 python3 "$orientar" --veredicto 2>&1 || true)
    case "$v" in
      *"sin publicar"*) sleep 10; espera=$((espera + 10)) ;;
      *) break ;;
    esac
  done
  case "$v" in
    "VEREDICTO: OK"*) : ;;                                  # todo bien: silencio
    "")               veredicto_line="⚠️ no pude comprobar el estado del dual boot" ;;
    *)                veredicto_line="⚠️ ${v#VEREDICTO: }" ;;
  esac
fi
log "veredicto del dual boot: ${veredicto_line:-OK}"

# --- Parche local del CLI (Ctrl+Q/Ctrl+C cortan la locucion) ---------------
# El parche vive fuera de git: si un `hermes update` deja los cambios locales
# aparcados en el autostash, las teclas dejan de cortar el audio y eso solo se
# nota al usarlas. Se comprueba al arrancar y SOLO se avisa si NO esta aplicado.
parche_line=""
parche_bin="$HOME/.local/bin/hermes-parche-ctrlq"
if [ -x "$parche_bin" ]; then
  if ! timeout 30 "$parche_bin" estado >/dev/null 2>&1; then
    parche_line="⚠️ parche Ctrl+Q/Ctrl+C del CLI NO aplicado (revisa: hermes-parche-ctrlq estado)"
  fi
fi
log "parche local del CLI: ${parche_line:-aplicado}"

# --- Import de arranque: ¿se integró aquí lo que publicó el otro sistema? ---
# Mismo punto que el aviso de Windows (verificar-import-arranque.ps1). El import corre antes
# del gateway (hermes-dual-sync-import.service es Before=hermes-gateway.service), así que
# normalmente ya ha terminado; la espera corta cubre el caso de que aún esté en curso y evita
# un «no consta» falso. Códigos: 0 integrado/sin novedades · 1 pendiente · 2 no consta · 3 no
# se pudo comprobar.
import_line=""
import_icon="⚠️"
import_code=""
verif_import="$HOME/Config/hermes/dual-boot/verificar-import-arranque.sh"
if [ -x "$verif_import" ]; then
  import_out=$(timeout 90 "$verif_import" --espera 30 2>&1)
  import_code=$?
  primera=$(printf '%s\n' "$import_out" | grep -m1 -v '^[[:space:]]*$')
  [ -n "$primera" ] || primera="no se pudo comprobar el import de arranque"
  import_line="$primera"
  [ "$import_code" = "0" ] && import_icon="🔄"
else
  import_line="no encuentro verificar-import-arranque.sh en ~/Config/hermes/dual-boot"
fi
log "import de arranque (código ${import_code:-?}): $import_line"

# --- Espera a que el gateway este realmente listo -------------------------
# "Listo" = servicio active Y adaptador de Telegram conectado despues de
# arrancar el servicio (no basta con que el proceso exista).
deadline=$(( $(date +%s) + TIMEOUT ))
t0=$(date +%s)
ready=0
while [ "$(date +%s)" -lt "$deadline" ]; do
  if systemctl --user is-active --quiet "$UNIT"; then
    svc_start=$(systemctl --user show -p ActiveEnterTimestamp --value "$UNIT" 2>/dev/null)
    svc_epoch=$(LC_ALL=C date -d "$svc_start" +%s 2>/dev/null) || svc_epoch=0
    # Fallback si systemd devolviera una fecha no parseable: basta con que la
    # conexion sea reciente respecto al inicio de este script.
    [ "$svc_epoch" -gt 0 ] || svc_epoch=$(( t0 - 120 ))
    last_seen=$(tail -n 400 "$LOG_FILE" 2>/dev/null \
      | grep -E 'Connected to Telegram \(polling mode\)|telegram connected' \
      | tail -1 | awk '{print $1" "$2}')
    if [ -n "$last_seen" ]; then
      seen_epoch=$(LC_ALL=C date -d "${last_seen/,/.}" +%s 2>/dev/null) || seen_epoch=0
      if [ "$seen_epoch" -ge "$svc_epoch" ] && [ "$seen_epoch" -gt 0 ]; then
        ready=1
        break
      fi
    fi
  fi
  sleep 3
done

# --- Registro de arranque (lo lee el agente; queda en el esquema) ---------
_registrar() {
  mkdir -p "$(dirname "$LOG_ARRANQUE")" 2>/dev/null || true
  {
    printf '%s  arranque: gateway listo\n' "$(date '+%F %T')"
    printf '%s  arranque: update -> %s\n' "$(date '+%F %T')" "$update_line"
    printf '%s  arranque: dual boot -> %s\n' "$(date '+%F %T')" "$dual_line"
    [ -n "${veredicto_line:-}" ] && printf '%s  arranque: veredicto -> %s\n' "$(date '+%F %T')" "$veredicto_line"
    [ -n "${parche_line:-}" ] && printf '%s  arranque: parche -> %s\n' "$(date '+%F %T')" "$parche_line"
    printf '%s  arranque: import -> %s\n' "$(date '+%F %T')" "$import_line"
  } >> "$LOG_ARRANQUE" 2>/dev/null || true
}

if [ "$ready" = "1" ] || [ "$FORZAR" = "1" ]; then
  _registrar
  extra=""
  [ -n "$parche_line" ] && extra="$extra
${parche_line}"
  [ -n "$veredicto_line" ] && extra="$extra
${veredicto_line}"
  extra="$extra
${import_icon} Import de arranque: ${import_line}"
  _send "✅ Hermes activo — gateway listo y Telegram conectado (arranque $(date +%H:%M)). Ya puedes escribirme.
🔄 Update: ${update_line}
🤝 Dual boot: ${dual_line}${extra}"
  exit $?
fi

if systemctl --user is-active --quiet "$UNIT"; then
  _send "⚠️ Hermes arranco pero Telegram no conecto en ${TIMEOUT}s. Revisa: journalctl --user -u hermes-gateway -n 50"
else
  _send "⚠️ Hermes no arranco: el servicio hermes-gateway no esta activo tras ${TIMEOUT}s. Revisa: systemctl --user status hermes-gateway"
fi
exit 1
