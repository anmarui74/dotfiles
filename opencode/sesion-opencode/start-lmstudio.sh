#!/usr/bin/env bash
# start-lmstudio.sh - Qwen3.8-9B Q6_K + RTX 4070 Ti SUPER (80k contexto)
set -euo pipefail

LMSTUDIO="/home/antonio/.lmstudio/bin/lms"
MODEL_ID="qwen3.8-9b"
CONTEXTO=81920
PORT_LM=1234
PORT_PROXY=4001

echo "╔════════════════════════════════════════════════════╗"
echo "║  Qwen3.8-9B Q6_K - 80k contexto                  ║"
echo "║  RTX 4070 Ti SUPER 16GB + Ryzen 9 7900 Zen4      ║"
echo "╚════════════════════════════════════════════════════╝"

# Verificar binario
if [ ! -f "$LMSTUDIO" ]; then
    echo "❌ Binario no encontrado: $LMSTUDIO"
    exit 1
fi

# Guardia de VRAM (25/10/2026): si Strata está en pie ocupa ~14,4 GB y el 9B no
# cabe ("unable to allocate CUDA0 buffer"). Como este script se ejecuta a
# petición de Antonio, se libera Strata automáticamente.
#   LMSTUDIO_KEEP_STRATA=1  → no lo para (fallará la carga si no cabe)
if curl -sf -m 3 http://127.0.0.1:8090/v1/models >/dev/null 2>&1; then
    if [ -n "${LMSTUDIO_KEEP_STRATA:-}" ]; then
        echo "⚠️  Strata está activo y NO se para (LMSTUDIO_KEEP_STRATA=1): el 9B no cabrá en VRAM."
    else
        echo "▶️  Strata está ocupando la VRAM → parando strata.service para hacerle sitio al 9B..."
        systemctl --user stop strata >/dev/null 2>&1 || true
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            curl -sf -m 2 http://127.0.0.1:8090/v1/models >/dev/null 2>&1 || break
            sleep 1
        done
        sleep 2
    fi
fi

# Iniciar servidor LM Studio si no está corriendo
if ! curl -s http://localhost:$PORT_LM/v1/models >/dev/null 2>&1; then
    echo "▶️  Arrancando LM Studio server..."
    "$LMSTUDIO" server start >/dev/null 2>&1
    sleep 3
fi
echo "✅ LM Studio activo puerto ${PORT_LM}"

# Comprobar si el modelo ya está cargado
if "$LMSTUDIO" ps 2>/dev/null | grep -q "$MODEL_ID"; then
    echo "✅ Modelo $MODEL_ID ya está cargado en VRAM, se omite recarga"
else
    echo "▶️  Liberando VRAM..."
    "$LMSTUDIO" unload --all >/dev/null 2>&1 || true
    sleep 2

    # Cargar Q6_K con 80k contexto
    echo "▶️  Cargando Qwen3.8-9B Q6_K con ${CONTEXTO} tokens de contexto..."
    if ! "$LMSTUDIO" load "$MODEL_ID" -c "$CONTEXTO" -y >/dev/null 2>&1; then
        echo "⚠️  Carga directa falló, intentando sin contexto específico..."
        "$LMSTUDIO" load "$MODEL_ID" -y >/dev/null 2>&1
    fi
    sleep 2
fi

CONTEXTO_REAL=$("$LMSTUDIO" ps 2>/dev/null | awk -v m="$MODEL_ID" '
  NR==1 { for (i=1; i<=NF; i++) if ($i == "CONTEXT") c=i }
  $0 ~ m && c { print $c; exit }')
echo "✅ Modelo cargado: ${CONTEXTO_REAL:-desconocido} tokens de contexto"

VRAM_USO=$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits 2>/dev/null || echo "N/A")
echo "✅ VRAM usado: ${VRAM_USO} MB / 16376 MB"

# Proxy: desde el 25/10/2026 lo gestiona la unidad lmstudio-proxy.service.
# Si la unidad existe, NO se mata ni se duplica (antes este bloque mataba el
# proxy de systemd y arrancaba otro a mano, chocando por el puerto).
if systemctl --user is-active --quiet lmstudio-proxy.service 2>/dev/null; then
    echo "✅ Proxy gestionado por systemd (lmstudio-proxy.service)"
elif systemctl --user cat lmstudio-proxy.service >/dev/null 2>&1; then
    echo "▶️  Arrancando proxy vía systemd..."
    systemctl --user start lmstudio-proxy.service || true
    sleep 2
else
    # Modo compatibilidad: sin unidad systemd, comportamiento antiguo
    if pgrep -f "lmstudio-proxy" >/dev/null 2>&1; then
        pkill -f "lmstudio-proxy" 2>/dev/null || true
        sleep 1
    fi
    echo "▶️  Iniciando proxy en puerto ${PORT_PROXY}..."
    setsid python3 /home/antonio/.config/opencode/lmstudio-proxy.py "$PORT_PROXY" < /dev/null > /tmp/lms-proxy.log 2>&1 &
    sleep 2
fi
echo "✅ Proxy activo en http://localhost:${PORT_PROXY}"

echo ""
echo "════════════════════════════════════════════════════"
echo "  Sistema listo para usar!"
echo "  API: http://localhost:${PORT_PROXY}/v1/chat/completions"
echo "  Modelo: $MODEL_ID"
echo "  Contexto: ${CONTEXTO} tokens"
echo "  Tokens/s: incluido en cada respuesta"
echo "════════════════════════════════════════════════════"
