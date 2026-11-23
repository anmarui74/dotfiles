#!/usr/bin/env bash
# ============================================================
# check-setup-completo.sh — Verificación OBLIGATORIA del
# setup-opencode-completo.sh ANTES de cada backup.
#
# Comprueba que el setup:
#  1. Tiene sintaxis válida (bash -n)
#  2. Pasa shellcheck sin errores reales (SC2016 en heredocs = OK)
#  3. TODOS los heredocs embebidos == archivos activos (uno a uno)
#  4. Contiene la estructura completa de pasos (1-19 + sub-pasos)
#  5. Los comandos que usa existen en el sistema
#  6. Los manuales no llevan más de 120 días sin revisar (aviso)
#  7. COBERTURA: todo fichero desplegable activo aparece en el instalador
#     (si falta uno, una instalación desde limpio lo perdería en silencio)
#
# NOTA: la comparación SHA256 activo == respaldo NO se hace aquí, porque este
# script corre ANTES de la copia (un cambio recién guardado daría un falso
# error). Esa comparación la hace backup-completo.sh en su paso 4/5.
#
# Este script se ejecuta AUTOMÁTICAMENTE desde backup-opencode.sh.
# Si falla algún punto, el backup se ABORTA (no se genera tarball).
# ============================================================

SETUP="$HOME/Config/opencode/sesion-opencode/setup-opencode-completo.sh"
ACTIVO="$HOME/.config/opencode"
LOG="$HOME/.config/opencode/data/setup-check.log"

log() { echo "[$(date '+%d/%m/%Y %H:%M:%S')] $*" | tee -a "$LOG"; }

ERRORS=0
WARNINGS=0

mkdir -p "$(dirname "$LOG")"
log "═══════════ VERIFICACIÓN DEL SETUP ═══════════"
log "Setup: $SETUP"

# ─── 1. ¿Existe el setup? ───
if [ ! -f "$SETUP" ]; then
    log "❌ ERROR: No existe $SETUP"
    log "El backup se ABORTA."
    exit 1
fi
log "✅ Setup encontrado ($(wc -l < "$SETUP") líneas)"

# ─── 2. Sintaxis (bash -n) ───
if bash -n "$SETUP" 2>/dev/null; then
    log "✅ Sintaxis válida (bash -n)"
else
    log "❌ ERROR: Sintaxis inválida"
    ERRORS=$((ERRORS+1))
fi

# ─── 3. Shellcheck (solo errores/warnings reales; SC2016 info = OK) ───
SC_OUT=$(shellcheck "$SETUP" 2>&1 | grep -E "SC[0-9]+" || true)
SC_INFO=$(echo "$SC_OUT" | grep -c "SC2016" || true)
SC_OTHER=$(echo "$SC_OUT" | grep -vE "SC2016" | grep -c "SC[0-9]+" || true)
if [ "$SC_OTHER" -gt 0 ] 2>/dev/null; then
    log "❌ ERROR: shellcheck reporta $SC_OTHER avisos no-SC2016"
    ERRORS=$((ERRORS+1))
else
    log "✅ Shellcheck limpio (${SC_INFO:-0} notas SC2016 intencionales, 0 errores)"
fi

# ─── 4. Estructura de pasos (1-19 + sub-pasos) ───
PASOS=$(grep -c '# PASO' "$SETUP")
if [ "$PASOS" -ge 19 ] 2>/dev/null; then
    log "✅ Estructura completa ($PASOS pasos)"
else
    log "❌ ERROR: Solo $PASOS pasos (esperado >= 19)"
    ERRORS=$((ERRORS+1))
fi

# ─── 5. Heredocs embebidos vs archivos activos (UNO A UNO) ───
# Usamos python3 para comparar byte a byte
HERE_RESULT=$(python3 - "$SETUP" "$ACTIVO" << 'PYEOF'
import re, json, sys

setup_path = sys.argv[1]
activo_dir = sys.argv[2]

with open(setup_path) as f:
    c = f.read()

def extract(delim):
    marker = f"<< '{delim}'\n"
    if marker not in c: return None
    start = c.index(marker) + len(marker)
    end = c.index(f"\n{delim}", start)
    return c[start:end+1]

def norm(s): return json.dumps(json.loads(s), sort_keys=True)

# Mapeo archivo -> delimitador (TODOS los embebidos en ~/.config/opencode)
archivos = {
    'opencode.json': 'JSONEOF', 'opencode-local.json': 'LOCALEOF', 'opencode-cloud.json': 'CLOUDEOF',
    'cli.json': 'TUIEOF',
    'AGENTS.md': 'AGEOF', '.env': 'ENVEOF',
    'instructions/contexto-extra.md': 'CTXEXTRAEOF',
    'sync-opencode.sh': 'SYNCEOF',
    'sync-obsidian.sh': 'SYNCOBSEOF',
    'mcp-fetch-fix.js': 'MCPFIXEOF',
    'init-opencode.sh': 'INITEOF', 'start-lmstudio-server.sh': 'SERVEREOF',
    'start-lmstudio.sh': 'LMSEOF', 'start-opencode-server.sh': 'STARTEOF',
    'start-opencode.sh': 'OPENCODEEOF', 'hardware-query.sh': 'HARDWARE-QUERY_SHEOF',
    'hardware-query.py': 'HARDWARE-QUERY_PYEOF',
    'check-nvidia-whitelist.sh': 'NVIDIA-WL_SHEOF',
    'check-mega-pr.sh': 'MEGA-PR_SHEOF',
    'lmstudio-proxy.py': 'LMPROXYEOF', 'lmstudio-metrics-server.py': 'METRICSSRVEOF',
    'opencode-go-proxy.py': 'GO_PROXYEOF',
    'data/onlyoffice-ai/inject-go-provider.py': 'INJECTGOEOF',
    'backup-opencode.sh': 'BKUEOF', 'bootstrap-ocv.sh': 'BOOTEOF',
    'backup-completo.sh': 'BACKUPCOMPLETOEOF',
    'check-documentacion.py': 'CHECKDOCEOF',
    'check-setup-completo.sh': 'CHECK-SETUP_SHEOF',
    'settings.lmstudio.json': 'LMSETEOF',
    'package.json': 'ROOTPKGEOF',
    'documentacion/hardware-info.md': 'HWINFOEOF',
    'documentacion/README-hardware.md': 'READMEHWEOF',
}

# Archivos embebidos fuera de activo_dir (con su ruta real)
extra_archivos = [
    ('timeline-completo', 'TIMELINE_SHEOF', '/home/antonio/.local/bin/timeline-completo'),
    ('speak', 'SPEAKEOF', '/home/antonio/.local/bin/speak'),
    ('speak-kokoro-gpu', 'SPEAKKOKOROEOF', '/home/antonio/.local/bin/speak-kokoro-gpu'),
    ('ver-video', 'VERVIDEOEOF', '/home/antonio/.local/bin/ver-video'),
    ('configurar-perfiles-zsh.sh', 'PERFILESZSH', '/home/antonio/.config/opencode/configurar-perfiles-zsh.sh'),
    ('package.json (plugin voz)', 'PLUGPKG', '/home/antonio/.config/opencode/opencode-voice-modified/package.json'),
    ('plugin voz index.js', 'PLUGINJS', '/home/antonio/.config/opencode/opencode-voice-modified/index.js'),
    ('plugin voz lib/stt.js', 'STTJS', '/home/antonio/.config/opencode/opencode-voice-modified/lib/stt.js'),
    ('plugin voz lib/tts.js', 'TTSJS', '/home/antonio/.config/opencode/opencode-voice-modified/lib/tts.js'),
    ('plugin voz lib/logger.js', 'LOGGERJS', '/home/antonio/.config/opencode/opencode-voice-modified/lib/logger.js'),
    ('plugin voz lib/session.js', 'SESSIONJS', '/home/antonio/.config/opencode/opencode-voice-modified/lib/session.js'),
    ('plugin voz lib/llm-client.js', 'LLMCLIENTJS', '/home/antonio/.config/opencode/opencode-voice-modified/lib/llm-client.js'),
    ('plugin sidebar mimocode tui.tsx', 'SIDEBARMMEOF', '/home/antonio/.config/opencode/plugins/sidebar-mimo/tui.tsx'),
    ('plugin nvidia-filter index.ts', 'NVPLUGINEOF', '/home/antonio/.config/opencode/plugins/nvidia-filter/index.ts'),
    ('systemd check-nvidia-whitelist.service', 'NVIDIAWL-SERVEOF', '/home/antonio/.config/systemd/user/check-nvidia-whitelist.service'),
    ('systemd check-nvidia-whitelist.timer', 'NVIDIAWL-TIMEREOF', '/home/antonio/.config/systemd/user/check-nvidia-whitelist.timer'),
    ('systemd check-mega-pr.service', 'CHECKMEGAPR-SERVEOF', '/home/antonio/.config/systemd/user/check-mega-pr.service'),
    ('systemd check-mega-pr.timer', 'CHECKMEGAPR-TIMEREOF', '/home/antonio/.config/systemd/user/check-mega-pr.timer'),
    ('systemd notify-failure@.service', 'NOTIFYFAIL-SERVEOF', '/home/antonio/.config/systemd/user/notify-failure@.service'),
    ('systemd sync-obsidian.service', 'SYNCOBS-SERVEOF', '/home/antonio/.config/systemd/user/sync-obsidian.service'),
    ('systemd sync-obsidian.path', 'SYNCOBS-PATHEOF', '/home/antonio/.config/systemd/user/sync-obsidian.path'),
    ('systemd opencode-go-proxy.service', 'GOUNITEOF', '/home/antonio/.config/systemd/user/opencode-go-proxy.service'),
    ('systemd opencode-serve.service', 'OCSERVEEOF', '/home/antonio/.config/systemd/user/opencode-serve.service'),
    ('systemd opencode-serve drop-in 10-esperar-red.conf', 'OCSERVEDROPINEOF', '/home/antonio/.config/systemd/user/opencode-serve.service.d/10-esperar-red.conf'),
    ('systemd lmstudio-proxy.service', 'LMPROXYUNITEOF', '/home/antonio/.config/systemd/user/lmstudio-proxy.service'),
    ('systemd qwen-model-load.service', 'QWENLOADEOF', '/home/antonio/.config/systemd/user/qwen-model-load.service'),
    ('systemd strata.service', 'STRATAEOF', '/home/antonio/.config/systemd/user/strata.service'),
]

ok = 0
fails = []
for fname, delim in archivos.items():
    emb = extract(delim)
    act_path = f"{activo_dir}/{fname}"
    if emb is None:
        fails.append(f"{fname} (heredoc {delim} no encontrado)")
        continue
    try:
        with open(act_path) as f:
            act = f.read()
    except FileNotFoundError:
        fails.append(f"{fname} (no existe en activo)")
        continue
    if fname.endswith('.json'):
        match = norm(emb) == norm(act)
    else:
        match = emb == act
    if match:
        ok += 1
    else:
        fails.append(f"{fname} (DIFIERE: activo {len(act)} vs embebido {len(emb)} chars)")

for fname, delim, path in extra_archivos:
    emb = extract(delim)
    if emb is None:
        fails.append(f"{fname} (heredoc {delim} no encontrado)")
        continue
    try:
        with open(path) as f:
            act = f.read()
    except FileNotFoundError:
        fails.append(f"{fname} (no existe en {path})")
        continue
    if emb == act:
        ok += 1
    else:
        fails.append(f"{fname} (DIFIERE: activo {len(act)} vs embebido {len(emb)} chars)")

total = len(archivos) + len(extra_archivos)
print(f"OK:{ok}")
print(f"TOTAL:{total}")
for f in fails:
    print(f"FAIL:{f}")
PYEOF
)

HERE_OK=$(echo "$HERE_RESULT" | grep "^OK:" | cut -d: -f2)
HERE_TOTAL=$(echo "$HERE_RESULT" | grep "^TOTAL:" | cut -d: -f2)
HERE_FAILS=$(echo "$HERE_RESULT" | grep "^FAIL:" | sed 's/^FAIL://')

if [ -z "$HERE_OK" ]; then
    log "❌ ERROR: La comparación de heredocs falló (python)"
    ERRORS=$((ERRORS+1))
elif [ -n "$HERE_FAILS" ]; then
    log "❌ ERROR: ${HERE_FAILS}"
    ERRORS=$((ERRORS+1))
else
    log "✅ Heredocs embebidos: ${HERE_OK}/${HERE_TOTAL:-0} coinciden con el activo"
fi

# ─── 6. Comandos que usa el setup existen ───
MISSING=""
for cmd in pkexec pacman pipx npm rustup go curl git sqlite3 systemctl; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        MISSING="$MISSING $cmd"
    fi
done
if [ -n "$MISSING" ]; then
    log "❌ ERROR: Comandos faltantes:$MISSING"
    ERRORS=$((ERRORS+1))
else
    log "✅ Comandos necesarios presentes (pkexec, pacman, pipx, npm, rustup, go, curl, git, sqlite3, systemctl)"
fi

# ─── 7. Antigüedad de los manuales (aviso, no bloquea) ───
# Un manual que no se revisa envejece en silencio: su cabecera lleva
# `rev. dd/mm/aaaa` y aquí se avisa si lleva más de 120 días sin tocarse.
DOCS="$ACTIVO/documentacion"
VIEJOS=""
if [ -d "$DOCS" ]; then
    for md in "$DOCS"/*.md; do
        [ -f "$md" ] || continue
        REV=$(grep -m1 -oE 'rev\. [0-9]{2}/[0-9]{2}/[0-9]{4}' "$md" | grep -oE '[0-9]{2}/[0-9]{2}/[0-9]{4}')
        [ -n "$REV" ] || continue
        DIAS=$(python3 -c "
import datetime,sys
try:
    d=datetime.datetime.strptime('$REV','%d/%m/%Y')
    print((datetime.datetime.now()-d).days)
except Exception:
    print('')
" 2>/dev/null)
        if [ -n "$DIAS" ] && [ "$DIAS" -gt 120 ] 2>/dev/null; then
            VIEJOS="$VIEJOS $(basename "$md")(${DIAS}d)"
        fi
    done
fi
if [ -n "$VIEJOS" ]; then
    log "⚠️ AVISO: manuales sin revisar desde hace >120 días:$VIEJOS"
    WARNINGS=$((WARNINGS+1))
else
    log "✅ Manuales con revisión reciente (≤120 días)"
fi

# ─── 8. Cobertura del instalador ───
# Todo fichero desplegable de la config activa (scripts, JSON, AGENTS.md, .env,
# plugins y los manuales que el setup embebe) debe aparecer en el instalador.
# Si falta uno, una instalación desde limpio lo perdería SIN AVISAR.
COB_RESULT=$(python3 - "$SETUP" "$ACTIVO" << 'PYEOF'
import glob, os, sys

setup_path, activo = sys.argv[1], sys.argv[2]
setup = open(setup_path, encoding="utf-8", errors="replace").read()

ficheros = []
for f in sorted(os.listdir(activo)):
    ruta = os.path.join(activo, f)
    if not os.path.isfile(ruta):
        continue
    if ".bak" in f or f in ("package-lock.json", "service.json"):
        continue
    if f.endswith((".sh", ".py", ".js", ".json")) or f in ("AGENTS.md", ".env"):
        ficheros.append(f)

for f in sorted(glob.glob(os.path.join(activo, "plugins", "**", "*"), recursive=True)):
    if os.path.isfile(f):
        ficheros.append(os.path.relpath(f, activo))

for f in ("documentacion/hardware-info.md", "documentacion/README-hardware.md"):
    ficheros.append(f)

falta = [f for f in ficheros if f not in setup]
print(f"TOTAL:{len(ficheros)}")
print(f"OK:{len(ficheros) - len(falta)}")
for f in falta:
    print(f"FALTA:{f}")
PYEOF
)

COB_TOTAL=$(echo "$COB_RESULT" | grep '^TOTAL:' | cut -d: -f2)
COB_OK=$(echo "$COB_RESULT" | grep '^OK:' | cut -d: -f2)
COB_FALTAN=$(echo "$COB_RESULT" | grep '^FALTA:' | sed 's/^FALTA://')

if [ -n "$COB_FALTAN" ]; then
    log "❌ ERROR: ficheros desplegables que NO están en el instalador:"
    echo "$COB_FALTAN" | while IFS= read -r f; do log "   · $f"; done
    log "   Añádelos al setup-opencode-completo.sh (heredoc + chmod) antes del backup."
    ERRORS=$((ERRORS+1))
elif [ -z "$COB_OK" ]; then
    log "❌ ERROR: la comprobación de cobertura falló (python)"
    ERRORS=$((ERRORS+1))
else
    log "✅ Cobertura del instalador: ${COB_OK}/${COB_TOTAL:-0} ficheros desplegables incluidos"
fi

# ─── Resultado final ───
if [ "$ERRORS" -gt 0 ]; then
    log "❌❌❌ VERIFICACIÓN FALLIDA ($ERRORS errores) — EL BACKUP SE ABORTA ❌❌❌"
    exit 1
else
    log "✅✅✅ VERIFICACIÓN COMPLETA: SETUP CORRECTO — SE PUEDE HACER EL BACKUP ✅✅✅"
    exit 0
fi
