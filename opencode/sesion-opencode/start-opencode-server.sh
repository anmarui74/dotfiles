#!/usr/bin/env bash
# start-opencode-server.sh - Prepara el/los motor(es) local(es) y abre OpenCode/OCV
#
# Motores locales:
#   - Strata (:8090)  → modelo Qwen3.8-Flash-Next IQ3_XXS, usa ~14,6 GB de los 16 GB de VRAM
#   - LM Studio (:1234) → qwen3.8-9b Q6_K 80k contexto, NO cabe en VRAM junto a Strata
# Por eso el lanzador carga UNO u OTRO, nunca los dos (pediría RAM/VRAM a la vez y el
# 9B acabaría en CPU o directamente fallando).
#
# POLÍTICA (16/11/2026): NINGÚN motor local se arranca sin petición explícita.
# `ocv` y `opencode` abren la TUI sin cargar modelos (0 GB de VRAM y 0 GB de RAM extra).
# Bajo petición:
#   STRATA=1 ocv          → Strata + Qwen3.8-Flash-Next (:8090)
#   LMSTUDIO=1 ocv        → LM Studio + modelo + proxy
#   ocv-local             → perfil local, con Strata por defecto (STRATA=1)
#
# Variables de control:
#   STRATA=1         → arranca Strata bajo petición
#   LMSTUDIO=1       → arranca LM Studio bajo petición (desactiva Strata)
#   SKIP_LMSTUDIO=1  → no toca LM Studio (perfiles cloud / pruebas)
#   SKIP_STRATA=1    → no arranca Strata (perfil del 9B: ocv-local)
#   STRATA_FORZAR=1  → alias de STRATA=1 (compatibilidad)
set -e

# Colores para output
VERDE='\033[0;32m'
AMARILLO='\033[1;33m'
ROJO='\033[0;31m'
NC='\033[0m'

info()  { echo -e "${VERDE}[+]${NC} $1"; }
aviso() { echo -e "${AMARILLO}[!]${NC} $1"; }
error() { echo -e "${ROJO}[X]${NC} $1"; }

LMS_SCRIPT="/home/antonio/.config/opencode/start-lmstudio.sh"
REAL_OPENCODE="${REAL_OPENCODE:-/usr/bin/opencode}"

STRATA_URL="http://127.0.0.1:8090/v1/models"
STRATA_ESPERA=90

strata_responde() {
    curl -s -m 3 -o /dev/null -w '%{http_code}' "$STRATA_URL" 2>/dev/null | grep -q '^200$'
}

# Si el 9B está cargado (por ejemplo, lo dejó qwen-model-load.service al encender),
# no queda VRAM para Strata: hay que soltarlo antes o el motor no arranca bien.
# Ojo: `lms ps` sin TTY no imprime nada; la fuente fiable es `lms ps --json` ([] = vacío).
liberar_lmstudio() {
    local lms="$HOME/.lmstudio/bin/lms"
    [ -x "$lms" ] || return 0
    local cargados
    cargados=$("$lms" ps --json 2>/dev/null | grep -c '"identifier"')
    if [ "${cargados:-0}" -eq 0 ]; then
        return 0
    fi
    aviso "Hay ${cargados} modelo(s) cargado(s) en LM Studio y Strata necesita la VRAM → descargando (lms unload --all)."
    "$lms" unload --all >/dev/null 2>&1 || aviso "No se pudo descargar el modelo de LM Studio."
}

# ¿Arrancar Strata? Solo si se pide EXPLÍCITAMENTE (política 16/11/2026).
strata_habilitado() {
    # Sin petición explícita no se carga nada.
    if [ -z "$STRATA" ] && [ -z "$STRATA_FORZAR" ]; then
        return 1
    fi
    # SKIP siempre gana.
    [ -n "$SKIP_STRATA" ] && return 1
    # Si se ha pedido LM Studio, Strata NO se arranca: no caben los dos.
    [ -n "$LMSTUDIO" ] && return 1
    # El perfil cloud no lleva motor local.
    case "${OPENCODE_CONFIG:-}" in
        *cloud*) return 1 ;;
    esac
    return 0
}

asegurar_strata() {
    if strata_responde; then
        info "Strata ya está en pie en :8090 (modelo cargado)."
        return 0
    fi

    local libre
    libre=$(free -g | awk '/^Mem:/ {print $7}')
    aviso "Strata no responde en :8090 → arrancando strata.service (RAM libre: ${libre} GB)..."
    if [ "${libre:-0}" -lt 15 ]; then
        aviso "Poca RAM libre (${libre} GB): el arranque puede ir lento. Libera con: lms unload --all"
    fi

    liberar_lmstudio
    systemctl --user start strata 2>&1 || {
        error "No se pudo arrancar strata.service. Revisa: journalctl --user -u strata -n 30"
        return 1
    }

    local i=0
    while [ "$i" -lt "$STRATA_ESPERA" ]; do
        if strata_responde; then
            info "Strata listo en :8090 (espera: ${i}s)."
            return 0
        fi
        sleep 2
        i=$((i + 2))
        if [ $((i % 20)) -eq 0 ]; then
            info "  ...esperando a Strata (${i}s, el modelo ocupa ~52 GB de RAM)"
        fi
    done

    error "Strata no abrió el puerto 8090 en ${STRATA_ESPERA}s. OpenCode arranca igual."
    return 1
}

# 1. LM Studio: NUNCA por defecto. Solo bajo petición explícita con LMSTUDIO=1
#    (el perfil local ya no lo pide: `ocv-local` usa Strata).
if [ -n "$SKIP_LMSTUDIO" ]; then
    aviso "Perfil cloud: NO se toca LM Studio ni se carga modelo local en VRAM."
elif [ -n "$LMSTUDIO" ]; then
    info "LM Studio solicitado: cargando servidor + modelo Qwen3.8-9B + proxy..."
    bash "$LMS_SCRIPT" || {
        error "Falló al cargar LM Studio + modelo."
        exit 1
    }
else
    info "LM Studio no se arranca por defecto (solo bajo petición: LMSTUDIO=1 ocv o start-lmstudio.sh)."
fi

# 2. Strata (motor local, solo bajo petición explícita)
if strata_habilitado; then
    asegurar_strata || true
else
    aviso "Strata no se arranca (sin petición explícita). Para cargarlo: STRATA=1 ocv"
fi

# 3. Ejecutar OpenCode (binario real)
info "Lanzando ${REAL_OPENCODE}..."
exec "${REAL_OPENCODE}" "$@"
