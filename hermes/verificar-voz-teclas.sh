#!/usr/bin/env bash
# Verifica los tres arreglos locales de voz y teclas de Hermes:
#   1. Ctrl+C corta la locución (sin dejar de interrumpir el turno).
#   2. Ctrl+Q SOLO corta la locución.
#   3. Un corte deliberado NO repite el audio (latch en Python + barge en el escritorio).
#
# Existe porque el update de Hermes deja el árbol limpio cuando el commit destino toca
# hermes_cli/cli_tui_mixin.py: el autostash choca, el recibo dice `outcome: success` y los
# parches desaparecen sin avisar (pasó el 11/12/2026 con v1.0.2). Ejecutarlo SIEMPRE después
# de actualizar.
#
# Uso:   verificar-voz-teclas.sh [--quiet]
# Salida: 0 = todo aplicado y el escritorio compilado con el parche; 1 = falta algo.
set -uo pipefail

REPO="${REPO:-$HOME/.hermes/hermes-agent}"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1
fallos=0
ok()  { [ "$QUIET" = 1 ] || printf '  ✅ %s\n' "$*"; }
ko()  { printf '  ❌ %s\n' "$*"; fallos=$((fallos + 1)); }

[ -d "$REPO/apps/desktop" ] || { echo "No encuentro el árbol de Hermes en $REPO"; exit 1; }

[ "$QUIET" = 1 ] || echo "── Voz y teclas de Hermes ($REPO) ──"

# ── 1 y 2: handlers de teclas (Python) ──────────────────────────────────────
py_out=$(cd "$REPO" && python3 - "$REPO" <<'PY'
import ast, sys, pathlib

repo = pathlib.Path(sys.argv[1])
src_path = repo / "hermes_cli/cli_tui_mixin.py"
src = src_path.read_text(encoding="utf-8", errors="replace")
tree = ast.parse(src)
lines = src.splitlines()
funcs = {}
for node in ast.walk(tree):
    if isinstance(node, ast.FunctionDef) and node.name in (
        "_tui_handle_ctrl_c", "_tui_handle_ctrl_q", "_tui_cut_tts"):
        funcs[node.name] = node

def body_text(node):
    return "\n".join(lines[node.lineno - 1:node.end_lineno])

problemas = []
if "_tui_cut_tts" not in funcs:
    problemas.append("CTRL_C: falta el método _tui_cut_tts")
else:
    cuerpo = body_text(funcs["_tui_cut_tts"])
    for token in ("mark_speech_interrupted", "stop_playback"):
        if token not in cuerpo:
            problemas.append(f"CORTE: _tui_cut_tts no usa {token}")

if "_tui_handle_ctrl_c" not in funcs:
    problemas.append("CTRL_C: falta _tui_handle_ctrl_c")
else:
    cuerpo = body_text(funcs["_tui_handle_ctrl_c"])
    if 'self._tui_cut_tts("Ctrl+C")' not in cuerpo:
        problemas.append("CTRL_C: no corta la locución (falta _tui_cut_tts(\"Ctrl+C\"))")
    if "request_hard_interrupt" not in cuerpo:
        problemas.append("CTRL_C: ha perdido la interrupción del turno")

if "_tui_handle_ctrl_q" not in funcs:
    problemas.append("CTRL_Q: falta _tui_handle_ctrl_q")
else:
    cuerpo = body_text(funcs["_tui_handle_ctrl_q"])
    if 'self._tui_cut_tts("Ctrl+Q")' not in cuerpo:
        problemas.append("CTRL_Q: no corta la locución")
    if "request_hard_interrupt" in cuerpo:
        problemas.append("CTRL_Q: vuelve a interrumpir el turno (debe hacer SOLO de mute)")

print("\n".join(problemas))
PY
)
if [ -z "$py_out" ]; then
  ok "Ctrl+C corta la locución y sigue interrumpiendo el turno"
  ok "Ctrl+Q solo corta la locución"
else
  while IFS= read -r linea; do ko "$linea"; done <<< "$py_out"
fi

# ── 3a: latch antirrepetición en Python ─────────────────────────────────────
mode="$REPO/speech/voice/mode.py"
if grep -q '^_playback_interrupted = threading.Event()' "$mode" 2>/dev/null; then
  if grep -A8 '^def stop_playback' "$mode" | grep -q '_playback_interrupted.set()'; then
    ok "Python: corte con latch (stop_playback no reintenta el reproductor)"
  else
    ko "Python: _playback_interrupted existe pero stop_playback no lo activa"
  fi
else
  ko "Python: falta el latch _playback_interrupted (un corte puede releer la frase)"
fi

# ── 3b: barge del escritorio ────────────────────────────────────────────────
# Desde v1.0.3 la sesión directa vive en su propio módulo (voice-direct-speech.ts)
ts="$REPO/apps/desktop/src/lib/voice-playback.ts"
direct="$REPO/apps/desktop/src/lib/voice-direct-speech.ts"
if [ -f "$ts" ]; then
  if [ -f "$direct" ] && grep -qF "const stop = () => settle('done')" "$direct"; then
    ok "Escritorio: un corte devuelve 'done' (no relee la respuesta entera)"
  elif [ "$(awk '/function openClientDirectSpeechSession/,/^}/' "$ts" | grep -cF "const stop = () => settle('done')")" -gt 0 ]; then
    ok "Escritorio: un corte devuelve 'done' (no relee la respuesta entera)"
  else
    ko "Escritorio: el stop de la sesión directa vuelve a poder devolver 'fallback'"
  fi
  if [ -f "$REPO/apps/desktop/src/lib/voice-playback.test.ts" ] \
     && grep -q 'resolves.toBe(true)' "$REPO/apps/desktop/src/lib/voice-playback.test.ts"; then
    ok "Escritorio: el test del barge espera true"
  else
    ko "Escritorio: el test del barge no está adaptado"
  fi
  # v1.0.4 añadió un rung nuevo, playPrerendered() (acks prerrenderizados de la
  # conversación de voz). Si devuelve false al cortar, use-auto-speak-replies suelta
  # su marca y la respuesta se relee entera: el mismo fallo, por otro camino.
  if [ -f "$ts" ] && awk '/async function playPrerendered/,/^}/' "$ts" | grep -q 'return true' \
     && ! awk '/async function playPrerendered/,/^}/' "$ts" | grep -q 'return false'; then
    ok "Escritorio: playPrerendered (ack prerrenderizado) no devuelve false al cortar"
  else
    ko "Escritorio: playPrerendered devuelve false al cortar (repite el ack)"
  fi
  # El bundle servido debe llevar el parche del barge, no solo ser más nuevo.
  bundle=$(ls -t "$REPO"/apps/desktop/dist/assets/main-*.js 2>/dev/null | head -1)
  if [ -z "$bundle" ]; then
    ko "Escritorio: no hay bundle compilado (dist/assets/main-*.js)"
  elif [ "$bundle" -nt "$ts" ]; then
    if python3 - "$bundle" <<'PY'
import re, sys
s = open(sys.argv[1], encoding="utf-8", errors="replace").read()
# La sesión directa registra su stop con host.track(...) y, parcheada, se minifica como
#   X=t.track(()=>v(`done`))
# sin parche queda  t.track(()=>v(p?`done`:`fallback`))  y la respuesta se relee entera.
BUENO = r'track\(\s*\(\)\s*=>\s*\w+\(\s*`done`\s*\)\s*\)'
MALO = r'track\(\s*\(\)\s*=>\s*\w+\(\s*\w+\?\s*`done`\s*:\s*`fallback`\s*\)\s*\)'
sys.exit(0 if (re.search(BUENO, s) and not re.search(MALO, s)) else 1)
PY
    then
      ok "Escritorio: bundle más nuevo que el fuente y con el stop directo parcheado"
    else
      ko "Escritorio: el bundle conserva el stop con 'fallback' — rebuild pendiente"
    fi
  else
    ko "Escritorio: bundle MÁS VIEJO que el parche — rebuild pendiente (hermes desktop --build-only --force-build)"
  fi
else
  ko "Escritorio: no encuentro apps/desktop/src/lib/voice-playback.ts"
fi

if [ "$fallos" -eq 0 ]; then
  [ "$QUIET" = 1 ] || echo "── Resultado: parches de voz y teclas OK ──"
  exit 0
fi
echo "── Resultado: $fallos comprobación(es) FALLIDA(S) ──"
exit 1
