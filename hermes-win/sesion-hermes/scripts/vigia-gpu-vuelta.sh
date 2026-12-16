#!/usr/bin/env bash
# Vigila si la RTX 4070 Ti SUPER vuelve tras el reinicio.
# Sin salida = nada que decir (el cron no manda mensaje). Una sola vez.

HH="$LOCALAPPDATA/hermes"
MARCA="$HH/logs/.gpu-vuelta-avisada"
[ -f "$MARCA" ] && exit 0

OUT=$(nvidia-smi --query-gpu=name,driver_version,temperature.gpu --format=csv,noheader 2>&1)

case "$OUT" in
  *"GPU is lost"*|*"No devices were found"*|*"not found"*|"")
    exit 0   # sigue caída: silencio
    ;;
  *)
    echo "✅ La GPU ha vuelto tras el reinicio:"
    echo "$OUT"
    echo ""
    echo "Ya puedes usar la RTX con normalidad. Si vuelve a caerse con el driver 32.0.16.2147, toca revertir a la versión anterior."
    : > "$MARCA"
    ;;
esac
