#!/bin/bash
# Envía la hoja de bolsillo al WhatsApp propio de Antonio (chat «Antonio Martinez Ruiz»).
# Se ejecuta en segundo plano: el arranque del navegador son 60-90 s y en primer plano
# lo mata el vigilante del gateway.
set -u
LOG="$HOME/.hermes/logs/envio-hoja-wa.log"
PDF="$HOME/.hermes/notas/mensajes-hijas-calendario.pdf"
{
  echo "=== $(date '+%d/%m/%Y %H:%M:%S') envío de la hoja al WhatsApp de Antonio ==="
  [ -s "$PDF" ] || { echo "FALLO: no existe $PDF"; exit 1; }
  echo "fichero: $PDF ($(stat -c%s "$PDF") bytes)"

  if ! curl -s --max-time 3 http://127.0.0.1:9222/json/version >/dev/null 2>&1; then
    echo "arrancando navegador con el perfil de WhatsApp…"
    setsid "$HOME/.local/bin/whatsapp-hermes" >/dev/null 2>&1 &
    for i in $(seq 1 40); do
      sleep 3
      curl -s --max-time 3 http://127.0.0.1:9222/json/version >/dev/null 2>&1 && { echo "CDP listo tras $((i*3)) s"; break; }
    done
  else
    echo "ya había un navegador con CDP en 9222"
  fi

  for i in $(seq 1 30); do
    curl -s --max-time 3 http://127.0.0.1:9222/json 2>/dev/null | grep -q "web.whatsapp.com" && { echo "pestaña de WhatsApp lista"; break; }
    sleep 3
  done

  cd /mnt/seagate/HermesSync/mensajes-semanal || exit 1
  /usr/bin/python3 wa-enviar-fichero.py "$PDF" "Antonio Martinez Ruiz" --enviar
  echo "exit=$?"
} >>"$LOG" 2>&1
