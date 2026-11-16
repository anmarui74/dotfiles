#!/usr/bin/env bash
# ==============================================================
# Bootstrap script: OpenCode Voice (OCV) - instalación desde limpio
# ==============================================================
# Uso: chmod +x bootstrap-ocv.sh && ./bootstrap-ocv.sh
# ==============================================================
set -euo pipefail

CONFIG_DIR="${HOME}/.config/opencode"
PLUGIN_DIR="${CONFIG_DIR}/opencode-voice-modified"
LOCAL_BIN="${HOME}/.local/bin"
SHARE_DIR="${HOME}/.local/share"
WHISPER_DIR="${SHARE_DIR}/whisper-cpp"

log()  { echo -e "\e[1;32m[INFO]\e[0m $*"; }
warn() { echo -e "\e[1;33m[WARN]\e[0m $*"; }
err()  { echo -e "\e[1;31m[ERR]\e[0m $*" >&2; }

# ---- 0. Setup symlink libggml-cpu.so.0 (whisper-cli lo necesita) ----
setup_ggml_cpu_symlink() {
  local BIN_DIR="${SHARE_DIR}/whisper-cpp/bin"
  local VARIANT=""
  # Elegir la mejor variante de CPU disponible (Ryzen 9 7900 = Zen 4)
  for cand in zen4 alderlake skylakex icelake haswell cascadelake x64 sse42; do
    if [ -f "${BIN_DIR}/libggml-cpu-${cand}.so" ]; then
      VARIANT="${cand}"
      break
    fi
  done
  if [ -n "${VARIANT}" ] && [ -f "${BIN_DIR}/libggml-cpu-${VARIANT}.so" ]; then
    ln -sf "libggml-cpu-${VARIANT}.so" "${BIN_DIR}/libggml-cpu.so.0"
    ln -sf "libggml-cpu-${VARIANT}.so" "${BIN_DIR}/libggml-cpu.so"
    log "Symlink libggml-cpu.so.0 -> libggml-cpu-${VARIANT}.so"
  else
    warn "No se encontró variante libggml-cpu-*.so para crear el symlink"
  fi
}

# ---- 1. Dependencias del sistema ----
log "Instalando dependencias del sistema..."
pkexec apt-get update -qq
pkexec apt-get install -y -qq \
  sox \
  pulseaudio-utils \
  pipx \
  nodejs npm 2>/dev/null || {
  warn "Algunos paquetes no están disponibles en los repositorios, se instalarán por otros medios."
  pkexec apt-get install -y -qq sox pulseaudio-utils pipx nodejs npm 2>/dev/null || true
}

mkdir -p "${LOCAL_BIN}"

# whisper-cli desde release oficial (no disponible en apt)
WHISPER_BIN="${SHARE_DIR}/whisper-cpp/bin/whisper-cli"
if [ ! -x "${LOCAL_BIN}/whisper-cli" ]; then
  mkdir -p "${SHARE_DIR}/whisper-cpp/bin"
  # Opción A: compilar con CUDA si hay GPU y nvcc (transcripción rápida)
  if command -v nvcc >/dev/null 2>&1 && command -v cmake >/dev/null 2>&1 && command -v gcc >/dev/null 2>&1; then
    log "Compilando whisper.cpp con CUDA (transcripción por GPU)..."
    WHISPER_TMP="$(mktemp -d)"
    git clone --depth 1 --branch v1.9.1 "https://github.com/ggml-org/whisper.cpp" "${WHISPER_TMP}/whisper-src"
    cmake -B "${WHISPER_TMP}/whisper-src/build" \
      -DGGML_CUDA=ON -DCMAKE_BUILD_TYPE=Release \
      "${WHISPER_TMP}/whisper-src" 2>/dev/null
    cmake --build "${WHISPER_TMP}/whisper-src/build" --config Release -j "$(nproc)" 2>/dev/null || true
    if [ -x "${WHISPER_TMP}/whisper-src/build/bin/whisper-cli" ]; then
      cp "${WHISPER_TMP}/whisper-src/build/bin/whisper-cli" "${WHISPER_BIN}"
      cp -dP "${WHISPER_TMP}"/whisper-src/build/bin/libggml*.so* "${SHARE_DIR}/whisper-cpp/bin/" 2>/dev/null || true
      setup_ggml_cpu_symlink
      log "whisper.cpp compilado con CUDA"
    else
      warn "Falló la compilación CUDA, usando versión CPU"
    fi
    rm -rf "${WHISPER_TMP}"
  fi
  # Opción B: descargar binario CPU si no se compiló
  if [ ! -x "${WHISPER_BIN}" ]; then
    log "Descargando whisper.cpp v1.9.1 (CPU)..."
    WHISPER_TMP="$(mktemp -d)"
    curl -sL -o "${WHISPER_TMP}/whisper-bin.tar.gz" \
      "https://github.com/ggml-org/whisper.cpp/releases/download/v1.9.1/whisper-bin-ubuntu-x64.tar.gz"
    tar -xzf "${WHISPER_TMP}/whisper-bin.tar.gz" -C "${WHISPER_TMP}"
    cp "${WHISPER_TMP}"/whisper-bin-ubuntu-x64/whisper-cli "${WHISPER_BIN}"
    cp "${WHISPER_TMP}"/whisper-bin-ubuntu-x64/*.so* "${SHARE_DIR}/whisper-cpp/bin/" 2>/dev/null || true
    setup_ggml_cpu_symlink
    rm -rf "${WHISPER_TMP}"
  fi
  cat > "${LOCAL_BIN}/whisper-cli" << 'WHISPEREOF'
#!/bin/bash
# Wrapper whisper-cli con CUDA: añade el directorio local a LD_LIBRARY_PATH
export LD_LIBRARY_PATH="/home/antonio/.local/share/whisper-cpp/bin:${LD_LIBRARY_PATH}"
exec /home/antonio/.local/share/whisper-cpp/bin/whisper-cli "$@"
WHISPEREOF
  chmod +x "${LOCAL_BIN}/whisper-cli"
  # Verificación: lanzar whisper-cli (debe resolver libggml-cpu.so.0)
  if "${LOCAL_BIN}/whisper-cli" --help >/dev/null 2>&1; then
    log "whisper-cli operativo (GPU/CUDA si hay nvidia)"
  else
    warn "whisper-cli no arranca: comprueba libggml*.so en ${SHARE_DIR}/whisper-cpp/bin"
  fi
fi

# ---- 2. edge-tts vía pipx ----
if ! pipx list 2>/dev/null | grep -q edge-tts; then
  log "Instalando edge-tts vía pipx..."
  pipx install edge-tts
else
  log "edge-tts ya instalado vía pipx"
fi

# ---- 3. Modelos whisper ----
log "Verificando modelos whisper..."
mkdir -p "${WHISPER_DIR}"

download_model() {
  local name="$1"
  local file="$2"
  if [ ! -f "${WHISPER_DIR}/${file}" ]; then
    log "Descargando modelo whisper: ${name}..."
    wget -q --show-progress \
      "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/${file}" \
      -O "${WHISPER_DIR}/${file}"
  else
    log "Modelo ${name} ya presente"
  fi
}

download_model "large-v3-turbo-q5_0" "ggml-large-v3-turbo-q5_0.bin"
download_model "small"              "ggml-small.bin"
download_model "base"               "ggml-base.bin"

# ---- 4. Directorio del plugin ----
log "Creando plugin opencode-voice..."
mkdir -p "${PLUGIN_DIR}"

# ---- 5. plugin/package.json (instalación via npm) ----
cat > "${PLUGIN_DIR}/package.json" << 'EOF'
{
  "name": "@renjfk/opencode-voice",
  "version": "0.6.0",
  "description": "Speech-to-text and text-to-speech for OpenCode.",
  "license": "MIT",
  "type": "module",
  "main": "index.js",
  "exports": { ".": { "import": "./index.js" }, "./tui": { "import": "./tui.js" } },
  "files": ["index.js", "tui.js", "lib"]
}
EOF

# ---- 6. script speak (edge-tts) ----
log "Instalando script speak..."
cat > "${LOCAL_BIN}/speak" << 'SPEAKEOF'
#!/usr/bin/env python3
import sys
import subprocess
import tempfile
import os
import re
import signal

ANSI_RE = re.compile(r'\x1b\[[0-9;]*[a-zA-Z]|\x1b\][^\x1b]*\x1b\\|\x1b[PX^_]|[^\x1b]*\x1b\\|\x1b][0-9;]*[\x07\x1b]|\x1b[=<>FGH]|\x1b[NOPQ\\]')
BOX_RE = re.compile(r'[\u2500-\u257f\u2500-\u257f\u2580-\u259f\u25a0-\u25ff]')
EMOJI_RE = re.compile(
    '['
    '\U0001F300-\U0001F9FF'   # Pictogramas, emoticonos, transporte, banderas
    '\U0001FA00-\U0001FA6F'   # Símbolos de ajedrez
    '\U0001FA70-\U0001FAFF'   # Símbolos adicionales
    '\u2600-\u27BF'           # Misceláneos y dingbats (✅, ⚠, ☀, ✂, etc.)
    '\u2300-\u23FF'           # Técnicos misceláneos (⏳, ⌨, ⏩, etc.)
    '\u25A0-\u25FF'           # Formas geométricas (■, □, ▲, ▼)
    '\u2B05-\u2B55'           # Flechas y símbolos varios (⬅, ⬛, ⭐)
    '\u2934-\u2935'           # Flechas suplementarias
    '\u3030\u303D'            # Símbolos de onda y alternancia
    '\u3297\u3299'            # Felicitaciones y secreto
    '\uFE00-\uFE0F'           # Selectores de variación de emoji
    '\u200D'                  # Zero width joiner
    ']+'
)

VOICE = os.environ.get("SPEAK_VOICE", "es-ES-AlvaroNeural")
RATE = os.environ.get("SPEAK_RATE", "+5%")
PITCH = os.environ.get("SPEAK_PITCH", "+0Hz")

_current_paplay = None

def _sigterm_handler(signum, frame):
    global _current_paplay
    if _current_paplay and _current_paplay.poll() is None:
        _current_paplay.kill()
    sys.exit(0)

signal.signal(signal.SIGTERM, _sigterm_handler)

def clean_line(text):
    text = ANSI_RE.sub("", text)
    text = BOX_RE.sub("", text)
    text = EMOJI_RE.sub("", text)
    text = re.sub(r'[⬝■▣●▸▀▄╹┃╻━┏┓┗┛┣┫┳┻╋┠┨┷┯┥┝┰┱┲┳┴┵┶┷┸┹┺┻┼┽┾┿╀╁╂╃╄╅╆╇╈╉╊╋]+', '', text)
    text = re.sub(r'[▰▱▔▏▎▍▌▋▊▉]+', '', text)
    text = ' '.join(text.split())
    return text.strip()

def ensure_ending_punctuation(text):
    """Asegura que la linea termine con un punto para pausa natural"""
    if not text:
        return text
    if text[-1] in '.!?':
        return text
    # Si ya termina con ..., se queda igual
    if text.endswith('...'):
        return text
    return text + '.'

def speak(text):
    global _current_paplay
    if not text:
        return
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        fname = f.name
    try:
        cmd = ["edge-tts", "--voice", VOICE, "--rate", RATE, "--pitch", PITCH,
               "--text", text, "--write-media", fname]
        subprocess.run(cmd, capture_output=True, timeout=60)
        _current_paplay = subprocess.Popen(["paplay", fname], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        _current_paplay.wait()
        _current_paplay = None
    except Exception:
        pass
    finally:
        try:
            os.unlink(fname)
        except OSError:
            pass

def main():
    lines = []
    for line in sys.stdin:
        line = line.rstrip("\n")
        clean = clean_line(line)
        if not clean or len(clean) < 4:
            continue
        if clean.lower() in ('build', 'opencode zen', 'max', 'tab', 'agents', 'ctrl+p', 'commands', 'tip'):
            continue
        lines.append(clean)

    if lines:
        # Unir con punto y espacio para pausa natural entre segmentos
        text = '. '.join(ensure_ending_punctuation(l) for l in lines)
        speak(text)

if __name__ == "__main__":
    main()
SPEAKEOF
chmod +x "${LOCAL_BIN}/speak"

# ---- 6b. speak-kokoro-gpu (TTS Kokoro; GPU por defecto, CPU de respaldo) ----
log "Instalando script speak-kokoro-gpu..."
cat > "${LOCAL_BIN}/speak-kokoro-gpu" << 'SPEAKKOKOROEOF'
#!/home/antonio/.local/share/tts-local/venv313/bin/python3
"""speak-kokoro-gpu: locucion local con Kokoro v1.0. GPU (CUDA) por defecto.

Misma interfaz que speak. Elige la voz ef_dora (Dora, femenina) por defecto.
Usa CUDAExecutionProvider (sin TensorRT) en la RTX 4070 Ti SUPER: ~3,7x mas
rapido que CPU en textos largos (RTF ~0,038). Si la VRAM esta ocupada por
Strata/LM Studio, usa CPU automaticamente (sigue siendo mas rapido que tiempo
real: ~1,3 s para 4 s de audio).

Uso:
    echo "Hola Antonio" | speak-kokoro-gpu
    cat respuesta.txt | speak-kokoro-gpu

Se pueden elegir otras voces de Kokoro v1.0 en espanol via env:
    VOZ=em_alex speak-kokoro-gpu < texto
"""
import os
import subprocess


def _elegir_provider():
    """GPU (CUDA) por defecto; CPU solo si no hay VRAM suficiente.

    Con Strata activo quedan ~300 MiB libres: el arranque en CUDA falla
    (BFCArena: Failed to allocate memory), así que se empieza en CPU. En cuanto
    haya VRAM libre (Strata/LM Studio parados) se usa CUDA automáticamente.
    Se puede forzar con ONNX_PROVIDER=CPUExecutionProvider o CUDAExecutionProvider.
    """
    if os.environ.get("ONNX_PROVIDER"):
        return os.environ["ONNX_PROVIDER"]
    try:
        salida = subprocess.run(
            ["nvidia-smi", "--query-gpu=memory.free", "--format=csv,noheader,nounits"],
            capture_output=True, text=True, timeout=2,
        ).stdout.strip().splitlines()
        libre = int(salida[0].strip()) if salida else None
    except Exception:
        libre = None
    if libre is not None and libre < 1536:
        return "CPUExecutionProvider"
    return "CUDAExecutionProvider"


os.environ.setdefault("ONNX_PROVIDER", _elegir_provider())
os.environ.setdefault("CUDA_MODULE_LOADING", "LAZY")
os.environ.setdefault("ORT_LOGGING_LEVEL", "3")

import sys
sys.path.insert(0, "/home/antonio/.local/share/tts-local/venv313/lib/python3.13/site-packages")

import re
import subprocess
import tempfile
import signal

from kokoro_onnx import Kokoro, EspeakConfig

KOKO_MODEL = os.path.expanduser("~/.local/share/kokoro/kokoro-v1.0.onnx")
KOKO_VOICES = os.path.expanduser("~/.local/share/kokoro/voices-v1.0.bin")
VOICE = os.environ.get("SPEAK_VOICE_KOKORO", "ef_dora")
LANC = "es"
SPEED = float(os.environ.get("SPEAK_SPEED", "1.0"))

ANSI_RE = re.compile(r'\x1b\[[0-9;]*[a-zA-Z]|\x1b\][^\x1b]*\x1b\\|\x1b[PX^_]|[^\x1b]*\x1b\\|\x1b][0-9;]*[\x07\x1b]|\x1b[=<>FGH]|\x1b[NOPQ\\]')
BOX_RE = re.compile(r'[\u2500-\u257f\u2580-\u259f\u25a0-\u25ff]')
EMOJI_RE = re.compile(
    '['
    '\U0001F300-\U0001F9FF'
    '\U0001FA00-\U0001FA6F'
    '\U0001FA70-\U0001FAFF'
    '\u2600-\u27BF'
    '\u2300-\u23FF'
    '\u25A0-\u25FF'
    '\u2B05-\u2B55'
    '\u2934-\u2935'
    '\u3030\u303D'
    '\u3297\u3299'
    '\uFE00-\uFE0F'
    '\u200D'
    ']+'
)

_current = None  # proceso paplay en curso (SIGTERM)

def _sigterm(signum, frame):
    global _current
    if _current and _current.poll() is None:
        try:
            _current.kill()
        except Exception:
            pass
    sys.exit(0)

signal.signal(signal.SIGTERM, _sigterm)

def clean_line(text):
    text = ANSI_RE.sub("", text)
    text = BOX_RE.sub("", text)
    text = EMOJI_RE.sub("", text)
    text = re.sub(r'[⬝■▣●▸▀▄╹┃╻━┏┓┗┛┣┫┳┻╋┠┨┷┯┥┝┰┱┲┳┴┵┶┷┸┹┺┻┼┽┾┿╀╁╂╃╄╅╆╇╈╉╊╋]+', '', text)
    text = re.sub(r'[▰▱▔▏▎▍▌▋▊▉]+', '', text)
    text = ' '.join(text.split())
    return text.strip()

def ensure_punct(text):
    if not text:
        return text
    if text[-1] in '.!?':
        return text
    if text.endswith('...'):
        return text
    return text + '.'

def speak_block(text):
    global _current
    if not text or len(text) < 4:
        return
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        fname = f.name
    try:
        audio, sr = ENGINE.create(text, voice=VOICE, lang=LANC, speed=SPEED)
        import soundfile as sf
        sf.write(fname, audio, sr)
        _current = subprocess.Popen(["paplay", fname],
                                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        # Si el sink no consume (p. ej. SPDIF sin señal), paplay se queda colgado
        # para siempre y el proceso se acumula en RAM/VRAM. Limite generoso:
        # 3x la duracion del audio + 30 s.
        duracion = len(audio) / float(sr)
        limite = max(60.0, duracion * 3 + 30)
        try:
            _current.wait(timeout=limite)
        except subprocess.TimeoutExpired:
            sys.stderr.write(f"KOKORO: paplay sin consumo tras {limite:.0f}s; se cancela\n")
            _current.kill()
            _current.wait()
        _current = None
    except Exception as e:
        sys.stderr.write(f"KOKORO ERR: {e}\n")
    finally:
        try:
            os.unlink(fname)
        except OSError:
            pass

def split_blocks(lines):
    text = ' '.join(ensure_punct(l) for l in lines if l)
    if not text:
        return []
    parts = []
    resto = text
    m = re.match(r'^.{40,}?[.!?]\s+', text)
    if m and len(text) > 200:
        parts.append(m.group(0).strip())
        resto = text[m.end():].strip()
    if resto:
        parts.append(resto)
    return parts

def main():
    lines = []
    for line in sys.stdin:
        line = line.rstrip("\n")
        clean = clean_line(line)
        if not clean or len(clean) < 4:
            continue
        if clean.lower() in ('build', 'opencode zen', 'max', 'tab', 'agents', 'ctrl+p', 'commands', 'tip'):
            continue
        lines.append(clean)
    if not lines:
        return

    global ENGINE
    cfg = EspeakConfig(lib_path="/usr/lib/libespeak-ng.so", data_path="/usr/share/espeak-ng-data")
    try:
        ENGINE = Kokoro(KOKO_MODEL, KOKO_VOICES, espeak_config=cfg)
    except Exception as e:
        # GPU primero; si falla (VRAM ocupada por Strata/LM Studio), CPU.
        os.environ["ONNX_PROVIDER"] = "CPUExecutionProvider"
        sys.stderr.write(f"KOKORO: GPU no disponible ({e}); reintentando en CPU\n")
        ENGINE = Kokoro(KOKO_MODEL, KOKO_VOICES, espeak_config=cfg)

    for block in split_blocks(lines):
        speak_block(block)

if __name__ == "__main__":
    main()
SPEAKKOKOROEOF
chmod +x "${LOCAL_BIN}/speak-kokoro-gpu"

# ---- 6c. ver-video (vídeo -> tira de fotogramas + audio transcrito) ----
log "Instalando script ver-video..."
cat > "${LOCAL_BIN}/ver-video" << 'VERVIDEOEOF'
#!/usr/bin/env bash
# ver-video: convierte un vídeo en algo que OpenCode pueda "ver" y entender.
#
# OpenCode solo envía imágenes al modelo (audio y vídeo no llegan, aunque el
# modelo los soporte). Este script:
#   1. Extrae N fotogramas repartidos por todo el vídeo.
#   2. Los monta en una sola imagen (tira de fotogramas).
#   3. Opcionalmente extrae el audio y lo transcribe con whisper (GPU por defecto,
#      CPU si Strata/LM Studio ocupan la VRAM).
#   4. Opcionalmente se lo pregunta al modelo con `opencode run`.
#
# Uso:
#   ver-video video.mp4                 # solo genera la tira y muestra la ruta
#   ver-video -a video.mp4              # + transcripción del audio
#   ver-video -p "¿Qué pasa en el vídeo?" video.mp4
#   ver-video -n 9 -w 640 -a -p "Resume" video.mp4
#
# Opciones:
#   -n N      fotogramas a extraer (def. 6)
#   -w PX     ancho de cada fotograma (def. 480)
#   -o RUTA   imagen de salida (def. /tmp/opencode/ver-video/<nombre>.png)
#   -a        extraer audio y transcribirlo con whisper
#   -m MODELO modelo de OpenCode (def. opencode-go/mimo-v2.6-flash)
#   -p TEXTO  pregunta al modelo (adjunta la tira de fotogramas)
#   -h        ayuda
set -euo pipefail

N=6
ANCHO=480
SALIDA=""
CON_AUDIO=0
MODELO="opencode-go/mimo-v2.6-flash"
PREGUNTA=""
VIDEO=""

uso() {
    sed -n '2,27p' "$0" | sed 's/^# \{0,1\}//'
    exit "${1:-0}"
}

while [ $# -gt 0 ]; do
    case "$1" in
        -n) N="$2"; shift 2 ;;
        -w) ANCHO="$2"; shift 2 ;;
        -o) SALIDA="$2"; shift 2 ;;
        -a) CON_AUDIO=1; shift ;;
        -m) MODELO="$2"; shift 2 ;;
        -p) PREGUNTA="$2"; shift 2 ;;
        -h|--help) uso 0 ;;
        -*) echo "Opción desconocida: $1" >&2; uso 1 ;;
        *)
            if [ -n "$VIDEO" ]; then
                echo "Solo se admite un vídeo" >&2; uso 1
            fi
            VIDEO="$1"; shift ;;
    esac
done

[ -n "$VIDEO" ] || { echo "Falta el vídeo. Usa -h para la ayuda." >&2; exit 1; }
[ -f "$VIDEO" ] || { echo "No existe: $VIDEO" >&2; exit 1; }
case "$N" in ''|*[!0-9]*) echo "-n debe ser un número" >&2; exit 1 ;; esac
[ "$N" -ge 1 ] || { echo "-n debe ser >= 1" >&2; exit 1; }

for c in ffmpeg ffprobe; do
    command -v "$c" >/dev/null 2>&1 || { echo "Falta $c (pacman -S ffmpeg)" >&2; exit 1; }
done

TMP="$(mktemp -d /tmp/ver-video.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$VIDEO" 2>/dev/null || echo 0)
case "$DUR" in ''|*[!0-9.]*) DUR=0 ;; esac

# Un fotograma cada DUR/N segundos (repartidos por todo el vídeo)
if awk -v d="$DUR" 'BEGIN{exit !(d>0)}'; then
    FPS=$(awk -v n="$N" -v d="$DUR" 'BEGIN{ printf "%.6f", n/d }')
else
    FPS=1
fi

ffmpeg -y -loglevel error -i "$VIDEO" \
    -vf "fps=${FPS},scale=${ANCHO}:-1" -frames:v "$N" \
    "$TMP/frame-%02d.png" 2>/dev/null || true

shopt -s nullglob
FRAMES=("$TMP"/frame-*.png)
shopt -u nullglob
[ ${#FRAMES[@]} -gt 0 ] || { echo "No se pudo extraer ningún fotograma de $VIDEO" >&2; exit 1; }

# Montaje: hasta 3 columnas; si no hay montage, una fila con convert
if [ -z "$SALIDA" ]; then
    BASE=$(basename "$VIDEO"); BASE="${BASE%.*}"
    SALIDA="/tmp/opencode/ver-video/${BASE}-$(date +%Y%m%d-%H%M%S).png"
fi
mkdir -p "$(dirname "$SALIDA")"

COLS=$(( ${#FRAMES[@]} < 3 ? ${#FRAMES[@]} : 3 ))
if command -v montage >/dev/null 2>&1; then
    montage "${FRAMES[@]}" -tile "${COLS}x" -geometry +4+4 -background white "$SALIDA"
elif command -v convert >/dev/null 2>&1; then
    convert "${FRAMES[@]}" +append "$SALIDA"
else
    echo "Hace falta ImageMagick (montage o convert)" >&2; exit 1
fi

echo "🎞️  Vídeo: $VIDEO"
awk -v d="$DUR" 'BEGIN{ if (d>0) printf "⏱️  Duración: %.1f s\n", d }'
echo "🖼️  Tira de fotogramas: $SALIDA (${#FRAMES[@]} de $N)"

TEXTO_AUDIO=""
if [ "$CON_AUDIO" -eq 1 ]; then
    echo "🎙️  Extrayendo audio y transcribiendo…"
    ffmpeg -y -loglevel error -i "$VIDEO" -vn -ac 1 -ar 16000 -c:a pcm_s16le "$TMP/audio.wav" 2>/dev/null || {
        echo "⚠️  No se pudo extraer el audio (¿el vídeo no tiene pista de audio?)" >&2
    }
    if [ -s "$TMP/audio.wav" ]; then
        if command -v whisper-cli >/dev/null 2>&1; then
            MODELO_WHISPER="$HOME/.local/share/whisper-cpp/ggml-large-v3-turbo-q5_0.bin"
            [ -f "$MODELO_WHISPER" ] || MODELO_WHISPER=$(ls "$HOME"/.local/share/whisper-cpp/ggml-*.bin 2>/dev/null | head -1)
            LIBRE=$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null | head -1 | tr -d ' ' || true)
            EXTRA=()
            if [ -n "${LIBRE:-}" ] && [ "${LIBRE:-0}" -lt 1536 ] 2>/dev/null; then
                EXTRA=(-ng)
            fi
            TEXTO_AUDIO=$(whisper-cli -m "$MODELO_WHISPER" -f "$TMP/audio.wav" -np -nt -l es "${EXTRA[@]}" 2>/dev/null \
                | tr '\n' ' ' | sed -E 's/\[[^]]*\]//g; s/^[[:space:]]+//; s/[[:space:]]+$//' || true)
            if [ -n "$TEXTO_AUDIO" ]; then
                echo "📝 Audio: $TEXTO_AUDIO"
            else
                echo "⚠️  No se pudo transcribir el audio" >&2
            fi
        else
            echo "⚠️  whisper-cli no está instalado; se omite la transcripción" >&2
        fi
    fi
fi

if [ -n "$PREGUNTA" ]; then
    command -v opencode >/dev/null 2>&1 || { echo "Falta opencode" >&2; exit 1; }
    PROMPT="$PREGUNTA"
    if [ -n "$TEXTO_AUDIO" ]; then
        PROMPT="$PROMPT

Transcripción del audio del vídeo (puede tener errores): $TEXTO_AUDIO"
    fi
    echo "🤖 Preguntando a $MODELO…"
    SKIP_LMSTUDIO=1 SKIP_STRATA=1 opencode run --standalone --model "$MODELO" \
        --file "$SALIDA" "$PROMPT"
fi
VERVIDEOEOF
chmod +x "${LOCAL_BIN}/ver-video"

# ---- 6d. funciones de perfil en ~/.zshrc (idempotente) ----
log "Configurando funciones de perfil en ~/.zshrc..."
cat > "${CONFIG_DIR}/configurar-perfiles-zsh.sh" << 'PERFILESZSH'
#!/usr/bin/env bash
# configurar-perfiles-zsh.sh - Añade/actualiza las funciones de perfil de OpenCode
# en ~/.zshrc de forma idempotente.
#
# Funciones que gestiona (dentro de un bloque marcado):
#   opencode-local / ocv-local   → perfil local con Strata (STRATA=1)
#   opencode-cloud / ocv-cloud   → perfil cloud (sin modelo local)
#
# - Hace copia de seguridad de ~/.zshrc antes de modificarlo.
# - Si el bloque ya existe, lo reemplaza (no duplica).
# - Si no existe, lo añade al final.
# - No toca `ocv` ni ninguna otra función.
#
# Uso: bash ~/.config/opencode/configurar-perfiles-zsh.sh [--check]
set -euo pipefail

ZSHRC="${ZSHRC:-$HOME/.zshrc}"
MODO="${1:-aplicar}"

python3 - "$ZSHRC" "$MODO" <<'PY'
import datetime
import os
import sys

zshrc = sys.argv[1]
modo = sys.argv[2]

inicio = "# >>> opencode perfiles locales >>>"
fin = "# <<< opencode perfiles locales <<<"

bloque = inicio + """
# Generado por configurar-perfiles-zsh.sh (rev. 16/11/2026). No editar a mano.
function opencode-local() {
    STRATA=1 OPENCODE_CONFIG="$HOME/.config/opencode/opencode-local.json" opencode "$@"
}

function ocv-local() {
    script -q -f -c "STRATA=1 OPENCODE_CONFIG=$HOME/.config/opencode/opencode-local.json REAL_OPENCODE=/usr/bin/opencode /home/antonio/.local/bin/opencode $*" /dev/null 2>&1
}

function opencode-cloud() {
    OPENCODE_CONFIG="$HOME/.config/opencode/opencode-cloud.json" SKIP_LMSTUDIO=1 opencode "$@"
}

function ocv-cloud() {
    script -q -f -c "OPENCODE_CONFIG=$HOME/.config/opencode/opencode-cloud.json SKIP_LMSTUDIO=1 REAL_OPENCODE=/usr/bin/opencode /home/antonio/.local/bin/opencode $*" /dev/null 2>&1
}
""" + fin

texto = ""
if os.path.exists(zshrc):
    texto = open(zshrc, encoding="utf-8").read()

if inicio in texto and fin in texto:
    a = texto.index(inicio)
    b = texto.index(fin, a) + len(fin)
    actual = texto[a:b]
    if actual == bloque:
        print("zshrc: bloque ya actualizado, sin cambios")
        sys.exit(0)
    if modo == "--check":
        print("zshrc: el bloque existe pero está desfasado")
        sys.exit(2)
    nuevo = texto[:a] + bloque + texto[b:]
    accion = "bloque actualizado"
else:
    if modo == "--check":
        print("zshrc: falta el bloque de perfiles")
        sys.exit(2)
    nuevo = (texto.rstrip("\n") + "\n\n" if texto else "") + bloque + "\n"
    accion = "bloque añadido"

if modo == "--check":
    sys.exit(2)

directorio = os.path.dirname(zshrc)
if directorio:
    os.makedirs(directorio, exist_ok=True)
if texto:
    sello = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    open(f"{zshrc}.bak-{sello}", "w", encoding="utf-8").write(texto)
open(zshrc, "w", encoding="utf-8").write(nuevo)
print(f"zshrc: {accion}")
PY
PERFILESZSH
chmod +x "${CONFIG_DIR}/configurar-perfiles-zsh.sh"
bash "${CONFIG_DIR}/configurar-perfiles-zsh.sh" || log "Aviso: no se pudieron configurar las funciones de perfil"

# ---- 7. tui.json ----
log "Configurando cli.json..."
cat > "${CONFIG_DIR}/cli.json" << 'TUIEOF'
{
  "$schema": "https://opencode.ai/v2/cli.json",
  "theme": {
    "name": "opencode"
  },
  "keybinds": {
    "session.rename": "f8"
  },
  "plugins": [
    {
      "package": "/home/antonio/.config/opencode/opencode-voice-modified",
      "options": {
        "endpoint": "http://127.0.0.1:8090/v1",
        "model": "qwen3.8-flash-next-iq3_xxs",
        "chatTemplateKwargs": { "enable_thinking": false }
      }
    },
    "-opencode.sidebar.context",
    "-opencode.sidebar.footer"
  ],
  "diffs": {
    "wrap": "word"
  },
  "session": {
    "sidebar": "auto",
    "scrollbar": false,
    "thinking": "show",
    "tps": true
  },
  "animations": true
}
TUIEOF

# ---- 7b. Plugin barra lateral estilo MiMoCode ----
log "Creando plugin sidebar mimocode..."
mkdir -p "${CONFIG_DIR}/plugins/sidebar-mimo"
cat > "${CONFIG_DIR}/plugins/sidebar-mimo/tui.tsx" << 'SIDEBARMMEOF'
/** @jsxImportSource @opentui/solid */
// opencode-sidebar-mimo — barra lateral estilo MiMoCode para OpenCode V2.
//
// Ubicación oficial de plugins CLI/TUI de V2: <config>/plugins/<nombre>/tui.tsx
// (auto-descubierto). NO lleva entrypoint de servidor (index.ts) a propósito:
// este plugin es solo de TUI.
//
// Añade a la barra lateral:
//   - Context (tokens, % usado, límite del modelo, t/s y coste)
//   - Directorio de trabajo
//   - Instrucciones (AGENTS.md / ficheros de config)
// Requiere desactivar el bloque nativo `opencode.sidebar.context` en cli.json
// (entrada "-opencode.sidebar.context") para no duplicar el Context.
import { Plugin } from "@opencode/plugin/tui"
import { createMemo, For, Show } from "solid-js"
import os from "node:os"
import path from "node:path"
import fs from "node:fs"

const money = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD" })

function compact(value: number): string {
  if (!Number.isFinite(value) || value <= 0) return "0"
  if (value >= 1_000_000) {
    const millions = value / 1_000_000
    return `${Number.isInteger(millions) ? millions : millions.toFixed(1)}M`
  }
  if (value >= 1_000) return `${Math.round(value / 1_000)}k`
  return `${value}`
}

type Usage = {
  tokens: number
  percent: number | null
  limit: number | null
  tps: number | null
  cost: number
}

function ContextView(props: { context: any; sessionID: string }) {
  const theme = () => props.context.theme
  const session = createMemo(() => props.context.data.session.get(props.sessionID))
  const messages = createMemo(() => props.context.data.session.message.list(props.sessionID) ?? [])
  const cost = createMemo(() => props.context.data.session.cost(props.sessionID) ?? 0)
  const models = createMemo(() => {
    const s = session()
    if (!s?.location) return [] as any[]
    return (props.context.data.location.model.list(s.location) ?? []) as any[]
  })

  const state = createMemo<Usage>(() => {
    const last = [...messages()]
      .reverse()
      .find((item: any) => item?.type === "assistant" && item?.tokens && item.tokens.output > 0)
    if (!last) return { tokens: 0, percent: null, limit: null, tps: null, cost: cost() }
    const t = last.tokens
    const tokens =
      (t.input ?? 0) + (t.output ?? 0) + (t.reasoning ?? 0) + (t.cache?.read ?? 0) + (t.cache?.write ?? 0)
    const model = models().find((m: any) => m?.providerID === last.model?.providerID && m?.id === last.model?.id)
    const limit = model?.limit?.context ?? null
    const created = last.time?.created
    const completed = last.time?.completed
    const tps =
      created && completed && completed > created && t.output > 0
        ? (t.output / (completed - created)) * 1000
        : null
    return {
      tokens,
      percent: limit ? Math.round((tokens / limit) * 100) : null,
      limit,
      tps,
      cost: cost(),
    }
  })

  return (
    <box>
      <text fg={theme().text.default}>
        <b>Context</b>
      </text>
      <text fg={theme().text.subdued}>{state().tokens.toLocaleString("en-US")} tokens</text>
      <text fg={theme().text.subdued}>{state().percent ?? 0}% used</text>
      <Show when={state().limit}>
        <text fg={theme().text.subdued}>limit {compact(state().limit!)}</text>
      </Show>
      <Show when={state().tps !== null}>
        <text fg={theme().text.subdued}>{Math.round(state().tps!)} t/s</text>
      </Show>
      <text fg={theme().text.subdued}>{money.format(state().cost)} spent</text>
    </box>
  )
}

function WorkingDirectoryView(props: { context: any }) {
  const directory = createMemo(() => {
    const dir = props.context.location?.directory
    if (!dir) return ""
    try {
      return props.context.ui.format.path(dir)
    } catch {
      return dir
    }
  })
  return (
    <Show when={directory()}>
      <box>
        <text fg={props.context.theme.text.default}>
          <b>Directorio de trabajo</b>
        </text>
        <text fg={props.context.theme.text.subdued}>{directory()}</text>
      </box>
    </Show>
  )
}

// Quita comentarios // y /* */ y comas finales para tolerar JSONC.
function stripJsonComments(input: string): string {
  let out = ""
  let inString = false
  let escaped = false
  let inLine = false
  let inBlock = false
  for (let i = 0; i < input.length; i++) {
    const ch = input[i]
    const next = input[i + 1]
    if (inLine) {
      if (ch === "\n") {
        inLine = false
        out += ch
      }
      continue
    }
    if (inBlock) {
      if (ch === "*" && next === "/") {
        inBlock = false
        i++
      }
      continue
    }
    if (inString) {
      out += ch
      if (escaped) escaped = false
      else if (ch === "\\") escaped = true
      else if (ch === '"') inString = false
      continue
    }
    if (ch === '"') {
      inString = true
      out += ch
      continue
    }
    if (ch === "/" && next === "/") {
      inLine = true
      i++
      continue
    }
    if (ch === "/" && next === "*") {
      inBlock = true
      i++
      continue
    }
    out += ch
  }
  return out.replace(/,(\s*[}\]])/g, "$1")
}

function loadInstructionPaths(): string[] {
  const dir = path.join(os.homedir(), ".config", "opencode")
  for (const file of ["opencode.json", "opencode.jsonc"]) {
    try {
      const raw = fs.readFileSync(path.join(dir, file), "utf8")
      const json = JSON.parse(stripJsonComments(raw))
      const list = Array.isArray(json.instructions) ? json.instructions : []
      return list
        .filter((item: unknown): item is string => typeof item === "string")
        .map((item: string) => (path.isAbsolute(item) ? item : path.join(dir, item)))
    } catch {
      // probar el siguiente formato
    }
  }
  return []
}

function InstructionsView(props: { context: any }) {
  const entries = loadInstructionPaths()
  return (
    <Show when={entries.length > 0}>
      <box>
        <text fg={props.context.theme.text.default}>
          <b>Instrucciones</b>
        </text>
        <For each={entries}>
          {(item) => (
            <box flexDirection="row" gap={1}>
              <text flexShrink={0} fg={props.context.theme.text.subdued}>
                •
              </text>
              <text fg={props.context.theme.text.subdued} wrapMode="word">
                {item}
              </text>
            </box>
          )}
        </For>
      </box>
    </Show>
  )
}

export default Plugin.define({
  id: "antonio.sidebar-mimo",
  setup(context) {
    // prepend: el grupo va ARRIBA del todo en la barra lateral
    // (por delante del bloque nativo de MCP). Orden interno:
    // Context -> Directorio de trabajo -> Instrucciones.
    const disposeContent = context.ui.slot({
      prepend: "sidebar.content",
      render: (props: any) => (
        <>
          <ContextView context={context} sessionID={props.sessionID} />
          <WorkingDirectoryView context={context} />
          <InstructionsView context={context} />
        </>
      ),
    })
    // Versión de OpenCode al final de la barra lateral
    const disposeFooter = context.ui.slot({
      append: "sidebar.footer",
      render: () => <text fg={context.theme.text.subdued}>{`OpenCode ${context.app.version}`}</text>,
    })
    return () => {
      disposeContent?.()
      disposeFooter?.()
    }
  },
})
SIDEBARMMEOF
mkdir -p "${CONFIG_DIR}/plugins/nvidia-filter"
cat > "${CONFIG_DIR}/plugins/nvidia-filter/index.ts" << 'NVPLUGINEOF'
// nvidia-filter — filtro de modelos NVIDIA para OpenCode V2.
//
// En V2 el campo V1 `provider.nvidia.whitelist` se IGNORA ("unsupported legacy
// setting"). Este plugin de servidor lo sustituye: lee el whitelist de los
// perfiles (la misma fuente de verdad que mantiene check-nvidia-whitelist.sh) y
// elimina del catálogo los modelos NVIDIA que no estén en él, de modo que el
// selector /models no muestre modelos retirados ni descartados.
//
// API V2 (v2.0.5): el transform de modelos es `ctx.model.transform`, cuyo
// editor expone `{ list(providerID?), get(providerID, modelID), update, remove }`.
// NOTA: `ctx.catalog.transform` NO existe en este build (fallaba con
// "undefined is not an object (evaluating 'ctx.catalog.transform')").
import fs from "node:fs"
import os from "node:os"
import path from "node:path"

function loadWhitelist(): string[] {
  const dir = path.join(os.homedir(), ".config", "opencode")
  const candidates = [process.env.OPENCODE_CONFIG, path.join(dir, "opencode.json")].filter(
    (item): item is string => typeof item === "string" && item.length > 0,
  )
  for (const file of candidates) {
    try {
      const json = JSON.parse(fs.readFileSync(file, "utf8"))
      const list = json?.provider?.nvidia?.whitelist ?? json?.providers?.nvidia?.whitelist
      if (Array.isArray(list) && list.length > 0) {
        return list.filter((item: unknown): item is string => typeof item === "string")
      }
    } catch {
      // probar el siguiente candidato
    }
  }
  return []
}

export default {
  id: "antonio.nvidia-filter",
  async setup(ctx: any) {
    if (typeof ctx?.model?.transform !== "function") {
      console.warn("[nvidia-filter] ctx.model.transform no disponible en este build; whitelist no aplicado")
      return
    }
    // Relee la whitelist desde disco en cada transform, para que los cambios
    // en opencode.json (o check-nvidia-whitelist.sh) se apliquen sin reiniciar
    // el servicio.
    await ctx.model.transform((editor: any) => {
      const allowed = new Set(loadWhitelist())
      if (allowed.size === 0) return
      for (const model of editor.list("nvidia")) {
        if (!allowed.has(model.id)) editor.remove("nvidia", model.id)
      }
    })
  },
}
NVPLUGINEOF

# Copiar archivos reales del plugin desde la copia de seguridad si existe
if [ -d "${HOME}/Config/opencode/sesion-opencode/opencode-voice-modified" ]; then
  log "Copiando plugin completo desde la copia de seguridad..."
  cp -r "${HOME}/Config/opencode/sesion-opencode/opencode-voice-modified/." "${PLUGIN_DIR}/"
fi

# ---- 8. npm dependencies del plugin ----
log "Instalando dependencias npm..."
cd "${CONFIG_DIR}"
if [ ! -f package.json ]; then
  cat > package.json << 'PKGEOF'
{
  "dependencies": {
    "@opencode-ai/plugin": "1.18.18"
  }
}
PKGEOF
fi
npm install --no-audit --no-fund 2>/dev/null || npm install

# ---- 9. Verificación final ----
log ""
log "=================================="
log " Instalación completada"
log "=================================="
log ""
log "Archivos instalados:"
ls -la "${PLUGIN_DIR}/"
ls -la "${LOCAL_BIN}/speak"
ls -la "${CONFIG_DIR}/cli.json"
ls -la "${WHISPER_DIR}/"
log ""
log "Para usar OCV:"
log "  1. edge-tts está listo (voz: es-ES-AlvaroNeural)"
log "  2. Modelos whisper: large-v3-turbo-q5_0, small, base"
log "  3. Inicia opencode en el TUI"
log "  4. Usa Ctrl+R para grabar voz, Leader+V para toggle TTS"
log ""
log "Actualizar plugin: npm install @renjfk/opencode-voice@latest en ${PLUGIN_DIR}"
log ""
log "Variables de entorno disponibles:"
log "  SPEAK_VOICE  (voz edge-tts, ej: es-ES-AlvaroNeural)"
log "  SPEAK_RATE   (velocidad, ej: +5%)"
log "  SPEAK_PITCH  (tono, ej: +0Hz)"
