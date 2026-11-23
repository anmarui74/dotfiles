#!/usr/bin/env bash
# verificar-import-arranque.sh — ¿se integró en este arranque el estado que publicó el otro
# sistema (la «memoria de intercambio» de Hermes entre Linux y Windows)?
#
# Equivalente Linux de windows/verificar-import-arranque.ps1. Lee el log del motor de
# sincronizacion (X/HermesSync/logs/<equipo>.log) y mira lo ocurrido desde que arrancó el
# equipo, sin tocar nada.
#
# Salida: una línea resumida (pensada para el aviso de Telegram) y, si aplica, líneas de
# detalle indentadas con tres espacios. Código de salida:
#   0 = integrado, o sin novedades del otro sistema (todo correcto)
#   1 = hay estado del otro sistema pendiente de integrar (o el import no terminó)
#   2 = no consta ninguna importación desde el arranque
#   3 = no se pudo comprobar (disco compartido, log o fecha no disponibles)
#
# Uso:
#   verificar-import-arranque.sh
#   verificar-import-arranque.sh --espera 30          # reintenta por si el import aún corre
#   verificar-import-arranque.sh --desde '23/11/2026 15:32' --margen 30
set -uo pipefail
export LC_ALL=C

COMUN="${HERMES_COMUN:-/mnt/seagate/HermesSync}"
COMUN_EXPLICITO=0
DESDE=""
MARGEN=30
ESPERA=0

while [ $# -gt 0 ]; do
  case "$1" in
    --desde)  DESDE="${2:-}"; shift 2 ;;
    --margen) MARGEN="${2:-30}"; shift 2 ;;
    --espera) ESPERA="${2:-0}"; shift 2 ;;
    --comun)  COMUN="${2:-}"; COMUN_EXPLICITO=1; shift 2 ;;
    -h|--help)
      sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *)
      echo "opción no reconocida: $1"
      exit 3 ;;
  esac
done

# --- 1) carpeta compartida ---------------------------------------------------
# La ruta de fstab es /mnt/seagate. Si el disco se montó por el gestor de escritorio,
# aparece en /run/media/<usuario>/<etiqueta>. Se prueban las dos antes de rendirse.
_es_comun() { [ -n "${1:-}" ] && [ -e "$1/.hermes-sync" ]; }
if ! _es_comun "$COMUN"; then
  if [ "$COMUN_EXPLICITO" = "1" ]; then
    echo "la carpeta compartida indicada no es HermesSync (falta .hermes-sync): $COMUN"
    exit 3
  fi
  hallada=""
  for cand in /mnt/seagate/HermesSync /run/media/"$USER"/SEAGATE/HermesSync /run/media/"$USER"/*/HermesSync; do
    if _es_comun "$cand"; then hallada="$cand"; break; fi
  done
  if [ -z "$hallada" ]; then
    echo "no encuentro la carpeta compartida HermesSync (esperaba $COMUN con .hermes-sync)"
    exit 3
  fi
  COMUN="$hallada"
fi

# --- 2) log del motor de este equipo ----------------------------------------
LOGS="$COMUN/logs"
HOST_ACTUAL="$(uname -n)"
LOG="$LOGS/$HOST_ACTUAL.log"
if [ ! -f "$LOG" ]; then
  # Respaldo: el .log más reciente que no sea el del otro equipo (PC-ANTONIO).
  LOG=""
  for cand in "$LOGS"/*.log; do
    [ -f "$cand" ] || continue
    case "$(basename "$cand")" in PC-ANTONIO.log) continue ;; esac
    if [ -z "$LOG" ] || [ "$cand" -nt "$LOG" ]; then LOG="$cand"; fi
  done
fi
if [ -z "$LOG" ] || [ ! -f "$LOG" ]; then
  echo "no encuentro el log del motor de sincronización en $LOGS"
  exit 3
fi

# --- 3) desde cuándo mirar ---------------------------------------------------
# Por defecto, el arranque del equipo (`uptime -s` -> 'AAAA-MM-DD HH:MM:SS').
etiqueta=""
if [ -z "$DESDE" ]; then
  desde_iso=$(uptime -s 2>/dev/null || true)
  if [ -z "$desde_iso" ]; then
    echo "no puedo saber cuándo arrancó el equipo (uptime -s)"
    exit 3
  fi
  etiqueta="arranque de Linux (${desde_iso:8:2}/${desde_iso:5:2}/${desde_iso:0:4} ${desde_iso:11:5})"
else
  # Acepta dd/mm/aaaa HH:MM[:SS] y aaaa-mm-dd HH:MM[:SS]; se normaliza a ISO.
  limpio=$(printf '%s' "$DESDE" | tr -s ' ' ' ' | sed 's/[[:space:]]*$//')
  if printf '%s' "$limpio" | grep -qE '^[0-9]{2}/[0-9]{2}/[0-9]{4}'; then
    desde_iso="$(printf '%s' "$limpio" | sed -E 's#^([0-9]{2})/([0-9]{2})/([0-9]{4})#\3-\2-\1#')"
  else
    desde_iso="$limpio"
  fi
  if ! printf '%s' "$desde_iso" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}'; then
    echo "fecha --desde no reconocida: '$DESDE' (usa dd/mm/aaaa HH:MM)"
    exit 3
  fi
  etiqueta="$(printf '%s' "$desde_iso" | sed -E 's#^([0-9]{4})-([0-9]{2})-([0-9]{2}) (.*)$#\3/\2/\1 \4#')"
fi
# Completar la hora si vino sin segundos y aplicar el margen.
case "${#desde_iso}" in
  16) desde_iso="$desde_iso:00" ;;
esac
corte_iso=$(date -d "$desde_iso $MARGEN seconds ago" '+%Y-%m-%d %H:%M:%S' 2>/dev/null) || corte_iso="$desde_iso"

# --- 4) lectura y clasificación ---------------------------------------------
# Las líneas del motor son '[dd/mm/aaaa HH:MM:SS] texto'. Se convierten a ISO para
# comparar por cadena (sin llamar a `date` por línea) y se descartan las anteriores al corte.
_eventos() {
  tail -n 20000 "$LOG" 2>/dev/null | awk -v corte="$corte_iso" '
    {
      if (substr($0,1,1) != "[") next
      d = substr($0,2,2); m = substr($0,5,2); a = substr($0,8,4); h = substr($0,13,8)
      if (d !~ /^[0-9][0-9]$/ || h !~ /^[0-9][0-9]:[0-9][0-9]:[0-9][0-9]$/) next
      iso = a "-" m "-" d " " h
      if (iso < corte) next
      print iso "\t" substr($0, 23)
    }'
}

resumen=""; codigo=2; detalle="log: $LOG"
import_de=""; import_fecha=""; import_sesiones=""; import_hora=""
integrado=0; empezado=0
esperado=0

while : ; do
  resumen=""; codigo=2
  import_de=""; import_fecha=""; import_sesiones=""; import_hora=""
  integrado=0; empezado=0

  while IFS=$'\t' read -r iso txt; do
    [ -n "${iso:-}" ] || continue
    hora="${iso:11:5}"
    case "$txt" in
      *"📥 Importando estado de"*)
        # «📥 Importando estado de 'PC-ANTONIO' publicado el 23/11/2026 15:22 (193 sesiones)»
        # El motor escribe el host entre comillas simples; se acepta también sin ellas.
        import_de=""
        import_fecha=""
        resto=$(printf '%s' "$txt" | sed -nE "s/.*Importando estado de '([^']+)' publicado el (.*)$/\1@\2/p")
        if [ -z "$resto" ]; then
          resto=$(printf '%s' "$txt" | sed -nE 's/.*Importando estado de ([^ ]+) publicado el (.*)$/\1@\2/p')
        fi
        if [ -n "$resto" ]; then
          import_de="${resto%%@*}"
          cola="${resto#*@}"
          import_fecha=$(printf '%s' "$cola" | sed -nE 's/^([0-9]{2}\/[0-9]{2}\/[0-9]{4} [0-9]{2}:[0-9]{2}).*/\1/p')
          import_sesiones=$(printf '%s' "$cola" | grep -oE '\(([0-9]+) sesiones\)' | grep -oE '[0-9]+' | head -1)
        fi
        import_hora="$hora"; empezado=1
        ;;
      *"✅ Importado"*)
        integrado=1; empezado=0; codigo=0
        if [ -n "$import_de" ]; then
          resumen="integrado a las $hora - estado de '$import_de' del $import_fecha (${import_sesiones:-?} sesiones)"
        else
          resumen="integrado a las $hora"
        fi
        ;;
      *"lo publicó este mismo equipo"*|*"lo publico este mismo equipo"*)
        integrado=1; codigo=0
        resumen="sin novedades del otro sistema (a las $hora lo publicado era de este equipo)"
        ;;
      *"Sin novedades de"*)
        integrado=1; codigo=0
        quien=$(printf '%s' "$txt" | sed -nE "s/.*Sin novedades de '([^']+)'.*/\1/p")
        [ -n "$quien" ] || quien=$(printf '%s' "$txt" | sed -nE 's/.*Sin novedades de ([^ ]+)( |\().*/\1/p')
        resumen="sin novedades de '${quien:-el otro sistema}' (a las $hora)"
        ;;
      *"No he podido integrar"*)
        codigo=1; integrado=0
        quien=$(printf '%s' "$txt" | sed -nE "s/.*integrar lo de '([^']+)'.*/\1/p")
        [ -n "$quien" ] || quien=$(printf '%s' "$txt" | sed -nE 's/.*integrar lo de ([^ ]+) .*/\1/p')
        resumen="no se pudo integrar lo de '${quien:-el otro sistema}' a las $hora (Hermes en uso); queda en el historial"
        ;;
      *"sin integrar"*)
        # «ERROR: hay estado más nuevo de 'X' sin integrar…» o «ℹ️  Hay estado más reciente…».
        # Si después llega el ✅, la vuelta siguiente lo sobrescribe con código 0.
        if [ "$integrado" = "0" ]; then
          codigo=1
          resumen="hay estado del otro sistema sin integrar a las $hora — $(printf '%s' "$txt" | sed 's/^[^[:alnum:]]*//')"
        fi
        ;;
    esac
  done < <(_eventos)

  # Sin ningún evento decisivo: si el import empezó pero no consta el ✅, tampoco es correcto.
  if [ "$codigo" = "2" ] && [ "$empezado" = "1" ]; then
    codigo=1
    resumen="el import de las $import_hora empezó y no consta que terminase"
  fi

  if [ "$codigo" != "2" ] || [ "$esperado" -ge "$ESPERA" ]; then break; fi
  sleep 5
  esperado=$((esperado + 5))
done

# --- 5) salida ---------------------------------------------------------------
case "$codigo" in
  0)
    [ -n "$resumen" ] || resumen="integrado"
    echo "$resumen"
    ;;
  1)
    echo "$resumen"
    echo "   $detalle"
    ;;
  2)
    echo "no consta ninguna importación desde $etiqueta"
    echo "   $detalle"
    echo "   revisa: systemctl --user status hermes-dual-sync-import"
    ;;
  3)
    echo "no se pudo comprobar el import de arranque"
    ;;
esac
exit "$codigo"
