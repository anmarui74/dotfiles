#!/usr/bin/env bash
# ============================================================
# check-nvidia-whitelist.sh — Verificación automática del
# whitelist de modelos NVIDIA (metodología 05/09/2026)
#
# Se ejecuta automáticamente CADA 15 DÍAS vía el timer
# systemd check-nvidia-whitelist.timer (días 1 y 16 de mes).
#
# Qué hace:
#   1. Verifica que los modelos del whitelist actual (opencode.json)
#      siguen operativos con HTTP 200 real.
#   2. Los que devuelven HTTP 410 Gone (end of life) se ELIMINAN
#      del whitelist.
#   3. Escanea el catálogo real (GET /v1/models) buscando modelos
#      NUEVOS (no vistos en la última ejecución).
#   4. A los nuevos les aplica la metodología completa:
#      HTTP 200 real → velocidad ≥ 10 tok/s → tool calling real.
#   5. Los que pasan TODO quedan como CANDIDATOS (log + notificación)
#      para revisión de Antonio — NO se añaden automáticamente.
#   6. Registra todo en data/nvidia-whitelist.log y guarda el
#      estado en data/nvidia-whitelist-state.json.
#   7. Notificación de escritorio si hay retirados o candidatos.
#
# No toca nada si no hay conexión o falta la API key.
# ============================================================

set -u

CONFIG_DIR="$HOME/.config/opencode"
AUTH_FILE="$HOME/.local/share/opencode/auth.json"
LOG_FILE="$CONFIG_DIR/data/nvidia-whitelist.log"
STATE_FILE="$CONFIG_DIR/data/nvidia-whitelist-state.json"
API_URL="https://integrate.api.nvidia.com/v1"
# Solo la base: el plugin nvidia-filter lee OPENCODE_CONFIG o, si no existe,
# opencode.json, y el servicio compartido siempre usa la base. Las copias del
# whitelist en local/cloud eran inertes (rev. 17/11/2026).
JSONS=("$CONFIG_DIR/opencode.json")
# Instalador canónico: sus heredocs deben seguir coincidiendo con los ficheros vivos
# (check-setup-completo.sh lo verifica y el backup se ABORTA si difieren). Como aquí
# se reescribe opencode.json, tras cada cambio se re-embebe su heredoc.
SETUP_FILE="$HOME/Config/opencode/sesion-opencode/setup-opencode-completo.sh"
MIN_TOKENS_PER_SEC=10
GENERATION_TOKENS=200
MAX_NEW_MODELS_PER_RUN=10   # límite de modelos nuevos probados por ejecución
CURL_TIMEOUT=60

log() {
    echo "[$(date '+%d/%m/%Y %H:%M:%S')] $*" >> "$LOG_FILE"
}

notif_error() {
    command -v notify-send >/dev/null 2>&1 && \
        notify-send -u critical "OpenCode: verificación NVIDIA" "$1" 2>/dev/null || true
}

# ------------------------------------------------------------
# 0. Guardia de interrupción (24/10/2026)
#    La ejecución del 18/10/2026 murió a los 10 s tras comprobar
#    5 de 7 modelos: no guardó estado y nadie se enteró porque el
#    script salía sin rastro de error. Este trap garantiza que
#    CUALQUIER salida no completada quede en el log y se notifique.
#    FIN_OK=1 solo se pone justo antes del exit 0 final.
# ------------------------------------------------------------
FIN_OK=0
trap_rc=0
trap 'trap_rc=$?; if [ "$FIN_OK" -ne 1 ]; then log "❌ Ejecución INTERRUMPIDA (código $trap_rc): estado NO guardado. Revisar este log."; notif_error "La comprobación quincenal se interrumpió (código $trap_rc). Revisa data/nvidia-whitelist.log"; fi' EXIT

# Aviso de caducidad: si el estado lleva más de 45 días sin actualizarse,
# el timer o el script están rotos aunque el servicio no falle.
if [ -f "$STATE_FILE" ]; then
    DIF_DIAS=$(python3 - "$STATE_FILE" << 'PYEOF' 2>/dev/null || echo ""
import json, sys, datetime
try:
    d = json.load(open(sys.argv[1]))
    u = d.get('ultima_ejecucion')
    if not u: print(""); raise SystemExit
    print((datetime.datetime.now() - datetime.datetime.fromisoformat(u)).days)
except Exception:
    print("")
PYEOF
)
    if [ -n "$DIF_DIAS" ] && [ "$DIF_DIAS" -gt 45 ] 2>/dev/null; then
        log "⚠️ Estado caducado: última ejecución hace ${DIF_DIAS} días."
        notif_error "La verificación del whitelist lleva ${DIF_DIAS} días sin completarse. Revisa el timer y el log."
    fi
fi

# ------------------------------------------------------------
# 1. Obtener API key de NVIDIA desde auth.json de OpenCode
# ------------------------------------------------------------
get_api_key() {
    if [ ! -f "$AUTH_FILE" ]; then
        echo ""
        return 1
    fi
    python3 -c "
import json, sys
try:
    with open('$AUTH_FILE') as f:
        d = json.load(f)
    nv = d.get('nvidia', {})
    key = nv.get('key', '') if isinstance(nv, dict) else ''
    print(key)
except Exception:
    print('')
"
}

# ------------------------------------------------------------
# 2. Leer el whitelist actual del primer perfil (todos iguales)
# ------------------------------------------------------------
get_current_whitelist() {
    python3 -c "
import json, sys
with open('$CONFIG_DIR/opencode.json') as f:
    d = json.load(f)
wl = d.get('providers', {}).get('nvidia', {}).get('whitelist', [])
print('\n'.join(wl))
"
}

# ------------------------------------------------------------
# 3. Leer el estado guardado de la última ejecución
# ------------------------------------------------------------
load_state() {
    if [ -f "$STATE_FILE" ]; then
        cat "$STATE_FILE"
    else
        echo '{"modelos_vistos": [], "descartados": {}, "retirados": {}}'
    fi
}

# ------------------------------------------------------------
# 4. Petición POST /chat/completions a un modelo
#    Devuelve: HTTP_CODE|completion_tokens|segundos|tool_calls
# ------------------------------------------------------------
chat_test() {
    local model="$1"
    local payload="$2"
    local start end seconds
    local resp code

    start=$(date +%s.%N)
    resp=$(curl -s --max-time "$CURL_TIMEOUT" -w '\n%{http_code}' -X POST \
        "$API_URL/chat/completions" \
        -H "Authorization: Bearer $API_KEY" \
        -H "Content-Type: application/json" \
        -d "$payload" 2>/dev/null)
    code="${resp##*$'\n'}"
    resp="${resp%$'\n'*}"

    if [ "$code" = "200" ]; then
        end=$(date +%s.%N)
        seconds=$(python3 -c "print(f'{$end - $start:.2f}')")
        # Extraer completion_tokens y tool_calls del JSON
        echo "$resp" | python3 -c "
import json, sys
try:
    d = json.load(sys.stdin)
    ct = d.get('usage', {}).get('completion_tokens', 0)
    msg = d.get('choices', [{}])[0].get('message', {})
    tc = 1 if msg.get('tool_calls') else 0
    print(f'200|{ct}|$seconds|{tc}')
except Exception:
    print('200|0|$seconds|0')
"
    else
        echo "$code|0|0|0"
    fi
}

# ------------------------------------------------------------
# 5. Prueba completa de un modelo nuevo (metodología 05/09/2026)
#    HTTP 200 → velocidad ≥ 10 tok/s → tool calling real
#    Salida: OK|tok/s|motivo  o  KO|0|motivo
# ------------------------------------------------------------
full_test_new_model() {
    local model="$1"
    local payload result code ct seconds toks
    local tool_payload tool_result tool_code tool_tc

    # Paso A: velocidad — generación real de texto SIN tools
    # (así completion_tokens mide generación de verdad, no solo tool calls)
    payload='{
        "model": "'"$model"'",
        "messages": [{"role": "user", "content": "Escribe un texto de unas 180 palabras sobre la historia de la informática."}],
        "max_tokens": '"$GENERATION_TOKENS"'
    }'

    result=$(chat_test "$model" "$payload")
    code="${result%%|*}"
    rest="${result#*|}"
    ct="${rest%%|*}"
    rest="${rest#*|}"
    seconds="${rest%%|*}"

    if [ "$code" != "200" ]; then
        case "$code" in
            410) echo "KO|0|HTTP 410 Gone (end of life)" ;;
            404) echo "KO|0|HTTP 404 sin endpoint de chat" ;;
            429) echo "KO|0|HTTP 429 rate limit" ;;
            *)   echo "KO|0|HTTP $code" ;;
        esac
        return
    fi

    # Calcular tok/s (evitar división por cero)
    toks=$(python3 -c "
ct = float('$ct'); sec = float('$seconds')
if sec <= 0 or ct <= 0: print('0')
else: print(f'{ct/sec:.1f}')
")

    # Paso B: exigir velocidad mínima
    if python3 -c "exit(0 if float('$toks') >= $MIN_TOKENS_PER_SEC else 1)"; then
        # Paso C: tool calling real, con prompt que EXIGE usar la herramienta
        # (antes se usaba el prompt de texto largo, que con tool_choice:auto NO
        #  dispara tool_calls → falso negativo "sin tool calling").
        # max_tokens 800 (antes 200): los modelos de razonamiento gastan decenas de
        # reasoning_tokens antes de llamar a la herramienta y con 200 parecían no
        # tener tool calling (comprobado en Windows el 13/12/2026).
        tool_payload='{
            "model": "'"$model"'",
            "messages": [{"role": "user", "content": "¿Qué hora es ahora mismo? Necesito la hora exacta: llama a la función get_current_time."}],
            "max_tokens": 800,
            "tools": [{
                "type": "function",
                "function": {
                    "name": "get_current_time",
                    "description": "Devuelve la hora actual",
                    "parameters": {"type": "object", "properties": {}}
                }
            }],
            "tool_choice": "auto"
        }'
        tool_result=$(chat_test "$model" "$tool_payload")
        tool_code="${tool_result%%|*}"
        tool_tc="${tool_result##*|}"
        if [ "$tool_code" != "200" ]; then
            echo "KO|$toks|tool test HTTP $tool_code"
        elif [ "$tool_tc" = "1" ]; then
            echo "OK|$toks|tool calling OK"
        else
            echo "KO|$toks|sin tool calling (inutilizable en OpenCode)"
        fi
    else
        echo "KO|$toks|solo $toks tok/s (mínimo $MIN_TOKENS_PER_SEC)"
    fi
}

# ------------------------------------------------------------
# 5b. Re-embeder el JSON vivo en el heredoc del instalador
# ------------------------------------------------------------
# Sin esto, cualquier alta/baja del whitelist deja setup-opencode-completo.sh
# desfasado y check-setup-completo.sh aborta el backup (pasó el 01/12/2026 con
# la retirada de meta/muse-glimmer-30b).
sync_setup_heredoc() {
    local jf="$1"
    [ -f "$SETUP_FILE" ] || { log "⚠️ Sin instalador canónico: no se re-embebe $jf"; return 0; }
    python3 - "$SETUP_FILE" "$jf" << 'PYEOF' 2>>"$LOG_FILE"
import os, sys
setup, jf = sys.argv[1], sys.argv[2]
delims = {'opencode.json': 'JSONEOF', 'opencode-local.json': 'LOCALEOF',
          'opencode-cloud.json': 'CLOUDEOF'}
delim = delims.get(os.path.basename(jf))
if not delim:
    raise SystemExit(0)
texto = open(setup, encoding='utf-8').read()
marca = "cat > \"$DIR_CONFIG/%s\" << '%s'\n" % (os.path.basename(jf), delim)
i = texto.find(marca)
if i < 0:
    raise SystemExit(1)
ini = i + len(marca)
fin = texto.find("\n" + delim + "\n", ini)
if fin < 0:
    raise SystemExit(1)
nuevo = open(jf, encoding='utf-8').read()
if not nuevo.endswith('\n'):
    nuevo += '\n'
open(setup, 'w', encoding='utf-8').write(texto[:ini] + nuevo + texto[fin + 1:])
PYEOF
    local rc
    rc=$?
    if [ "$rc" -eq 0 ]; then
        log "✅ Heredoc $jf re-embebido en setup-opencode-completo.sh"
    else
        log "⚠️ No se pudo re-embeder $jf en el instalador (revisar a mano)"
    fi
}

# ------------------------------------------------------------
# 6. Actualizar el whitelist en la base (opencode.json)
# ------------------------------------------------------------
update_whitelist() {
    local new_wl="$1"
    local wl_json
    wl_json=$(python3 -c "
import json
wl = '''$new_wl'''.strip().split('\n')
wl = [m for m in wl if m.strip()]
print(json.dumps(wl))
")
    local ok=0
    # Backups fuera de la raíz de la config (antes $jf.bak dejaba .bak sueltos).
    local bdir="$CONFIG_DIR/data/backups"
    mkdir -p "$bdir" 2>/dev/null || true
    for jf in "${JSONS[@]}"; do
        if [ -f "$jf" ]; then
            local bak="$bdir/$(basename "$jf").bak"
            cp "$jf" "$bak" 2>/dev/null
            # Edición quirúrgica del array: se conserva el formato del fichero para que
            # el heredoc JSONEOF de setup-opencode-completo.sh siga coincidiendo
            # (rev. 28/11/2026: antes se reescribía con json.dump y reformateaba todo).
            if python3 -c "
import json, re
p = '$jf'
nuevos = json.loads('''$wl_json''')
texto = open(p, encoding='utf-8').read()
json.loads(texto)
m = re.search(r'(?m)^(\s*)\"whitelist\": \[[^]]*\]', texto)
if not m:
    raise SystemExit(1)
ind = m.group(1)
bloque = ind + '\"whitelist\": [\n' + ',\n'.join(ind + '  ' + json.dumps(x, ensure_ascii=False) for x in nuevos) + '\n' + ind + ']'
texto2, n = re.subn(r'(?m)^\s*\"whitelist\": \[[^]]*\]', lambda _: bloque, texto, count=1)
if n != 1:
    raise SystemExit(1)
json.loads(texto2)
open(p, 'w', encoding='utf-8').write(texto2)
" 2>>"$LOG_FILE"; then
                log "✅ Whitelist actualizado en $jf"
                sync_setup_heredoc "$jf"
            else
                log "❌ ERROR actualizando $jf (restaurando backup)"
                cp "$bak" "$jf" 2>/dev/null
                ok=1
            fi
        fi
    done
    return $ok
}

# ============================================================
# MAIN
# ============================================================
mkdir -p "$CONFIG_DIR/data"

API_KEY=$(get_api_key)
if [ -z "$API_KEY" ]; then
    log "❌ No se encontró la API key de NVIDIA en $AUTH_FILE. Abortando."
    exit 1
fi

# Comprobar conexión con el catálogo
CATALOG=$(curl -s --max-time 30 "$API_URL/models" -H "Authorization: Bearer $API_KEY" 2>/dev/null)
if [ -z "$CATALOG" ] || ! echo "$CATALOG" | python3 -c "import json,sys; json.load(sys.stdin)" 2>/dev/null; then
    log "⚠️ Sin conexión con la API de NVIDIA o respuesta inválida. No se toca nada."
    exit 0
fi

# Lista de modelos del catálogo real
CATALOG_MODELS=$(echo "$CATALOG" | python3 -c "
import json, sys
d = json.load(sys.stdin)
print('\n'.join(m.get('id', '') for m in d.get('data', []) if m.get('id')))
")

# Whitelist actual
CURRENT_WL=$(get_current_whitelist)
log "🔍 Verificación quincenal del whitelist NVIDIA (${CURRENT_WL:-vacío})"

# Estado previo
STATE=$(load_state)
SEEN=$(echo "$STATE" | python3 -c "import json,sys; print('\n'.join(json.load(sys.stdin).get('modelos_vistos', [])))")

CHANGES=""
NEW_WL="$CURRENT_WL"
RETIRED=""
ADDED=""

# --- Fase 1: verificar los modelos del whitelist actual ---
if [ -n "$CURRENT_WL" ]; then
    while IFS= read -r model; do
        [ -z "$model" ] && continue
        payload='{"model": "'"$model"'", "messages": [{"role": "user", "content": "hola"}], "max_tokens": 5}'
        result=$(chat_test "$model" "$payload")
        code="${result%%|*}"
        # Reintentar sobrecarga/errores transitorios (metodología 05/09/2026):
        # 429/500/503/timeout(000) se reintentan con más margen antes de decidir
        if [ "$code" = "429" ] || [ "$code" = "500" ] || [ "$code" = "503" ] || [ "$code" = "000" ]; then
            log "🔄 $model → HTTP $code, reintentando (sobrecarga/transitorio)..."
            sleep 5
            result=$(chat_test "$model" "$payload")
            code="${result%%|*}"
        fi
        case "$code" in
            200)
                log "✅ $model operativo (HTTP 200)"
                ;;
            410)
                log "🔴 $model RETIRADO (HTTP 410 Gone) → se elimina del whitelist"
                RETIRED="$RETIRED
$model"
                NEW_WL=$(echo "$NEW_WL" | grep -v "^$model$")
                CHANGES="yes"
                ;;
            *)
                log "⚠️ $model respuesta inesperada (HTTP $code). Se mantiene."
                ;;
        esac
    done <<< "$CURRENT_WL"
fi

# --- Fase 2: buscar modelos NUEVOS en el catálogo ---
NEW_CANDIDATES=$(echo "$CATALOG_MODELS" | grep -vxF -f <(printf '%s\n' "$SEEN" "$CURRENT_WL" | grep -v '^$') || true)
NEW_CANDIDATES=$(echo "$NEW_CANDIDATES" | grep -v '^$' || true)

if [ -n "$NEW_CANDIDATES" ]; then
    log "🔎 Modelos nuevos detectados en el catálogo: $(echo "$NEW_CANDIDATES" | wc -l)"
    COUNT=0
    while IFS= read -r model; do
        [ -z "$model" ] && continue
        COUNT=$((COUNT + 1))
        [ "$COUNT" -gt "$MAX_NEW_MODELS_PER_RUN" ] && { log "⏸️  Límite de $MAX_NEW_MODELS_PER_RUN modelos nuevos por ejecución alcanzado."; break; }
        log "🧪 Probando modelo nuevo: $model"
        verdict=$(full_test_new_model "$model")
        status="${verdict%%|*}"
        detail="${verdict#*|}"
        if [ "$status" = "OK" ]; then
            toks="${detail%%|*}"
            log "🎉 $model PASA la metodología ($toks tok/s, tool calling OK) → CANDIDATO para el whitelist (revisión manual)"
            ADDED="$ADDED
$model"
        else
            motivo="${detail#*|}"
            log "❌ $model descartado: $motivo"
        fi
    done <<< "$NEW_CANDIDATES"
else
    log "✅ Sin modelos nuevos en el catálogo."
fi

# --- Fase 3: aplicar cambios al whitelist si hay retirados ---
if [ "$CHANGES" = "yes" ]; then
    NEW_WL=$(echo "$NEW_WL" | grep -v '^$' | sort -u)
    if update_whitelist "$NEW_WL"; then
        log "📝 Whitelist actualizado ($(echo "$NEW_WL" | wc -l) modelos):"
        echo "$NEW_WL" | while IFS= read -r m; do log "   - $m"; done
    else
        log "❌ Error al actualizar el whitelist. Revisar data/backups/opencode.json.bak."
    fi
else
    log "ℹ️ Sin retirados: el whitelist no se modifica."
fi

# --- Fase 3b: notificar si hubo cambios o candidatos ---
if [ "$CHANGES" = "yes" ] || [ -n "$ADDED" ]; then
    if command -v notify-send >/dev/null 2>&1; then
        MSG=""
        [ -n "$RETIRED" ] && MSG="${MSG}Retirados (eliminados del whitelist):\n$(echo "$RETIRED" | grep -v '^$' | sed 's/^/  • /')\n"
        [ -n "$ADDED" ] && MSG="${MSG}Candidatos nuevos (revisar para añadir):\n$(echo "$ADDED" | grep -v '^$' | sed 's/^/  • /')\n"
        notify-send -u normal "OpenCode: verificación NVIDIA quincenal" \
            "$(printf '%b' "$MSG")" 2>/dev/null || true
    fi
fi

# --- Fase 4: guardar estado de la ejecución ---
# Los datos se pasan a Python mediante ficheros temporales (no por
# interpolación dentro del código), para que comillas, saltos de línea o
# backslashes del catálogo/estado no rompan el guardado (bug detectado el
# 11/09/2026: la ejecución del 09/09 no llegó a persistir el estado).
STATE_TMP=$(mktemp)
CATALOG_TMP=$(mktemp)
RETIRED_TMP=$(mktemp)
printf '%s' "$STATE" > "$STATE_TMP"
printf '%s' "$CATALOG_MODELS" > "$CATALOG_TMP"
printf '%s' "$RETIRED" > "$RETIRED_TMP"
python3 - "$STATE_FILE" "$STATE_TMP" "$CATALOG_TMP" "$RETIRED_TMP" << 'PYEOF' 2>>"$LOG_FILE" || log "⚠️ No se pudo guardar el estado en $STATE_FILE"
import json, sys, datetime

state_file, state_in, catalog_in, retired_in = sys.argv[1:5]

try:
    with open(state_in) as f:
        state = json.load(f)
except Exception:
    state = {"modelos_vistos": [], "descartados": {}, "retirados": {}}

state['ultima_ejecucion'] = datetime.datetime.now().strftime('%Y-%m-%dT%H:%M:%S')

with open(catalog_in) as f:
    models = [m.strip() for m in f.read().split('\n') if m.strip()]
state['modelos_vistos'] = models

with open(retired_in) as f:
    ret = [m.strip() for m in f.read().split('\n') if m.strip()]
hoy = datetime.date.today().isoformat()
for m in ret:
    state.setdefault('retirados', {})[m] = {'fecha': hoy, 'http': 410}

with open(state_file, 'w') as f:
    json.dump(state, f, indent=2, ensure_ascii=False)
    f.write('\n')
PYEOF
rm -f "$STATE_TMP" "$CATALOG_TMP" "$RETIRED_TMP"

log "🏁 Verificación completada."
FIN_OK=1
exit 0
