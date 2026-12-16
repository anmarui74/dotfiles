#!/bin/bash
# Instala el rescate automatico de GPU de Hermes en Linux. Debe correr como root.
# Lanzar con:  sudo /home/antonio/Config/hermes/instalar-rescate-gpu.sh
out=/home/antonio/.hermes/cache/scratch/instalar-rescate.log
{
  echo "=== $(date '+%Y-%m-%d %H:%M:%S') instalando rescate GPU"
  echo "uid=$(id -u)"
  install -m 0755 /home/antonio/Config/hermes/hermes-rescate-gpu.py /usr/local/sbin/hermes-rescate-gpu || exit 1
  install -m 0644 /home/antonio/Config/hermes/units/hermes-rescate-gpu.service /etc/systemd/system/ || exit 1
  install -m 0644 /home/antonio/Config/hermes/units/hermes-rescate-gpu.timer /etc/systemd/system/ || exit 1
  systemctl daemon-reload
  systemctl enable --now hermes-rescate-gpu.timer
  echo "--- estado del timer:"
  systemctl is-enabled hermes-rescate-gpu.timer
  systemctl is-active hermes-rescate-gpu.timer
  systemctl list-timers hermes-rescate-gpu.timer --no-pager
  echo "--- prueba en seco (GPU sana: debe salir limpio en 1-2 s):"
  systemctl start hermes-rescate-gpu.service
  systemctl show -p Result -p ExecMainStatus hermes-rescate-gpu.service
  echo "--- ficheros instalados:"
  ls -l /usr/local/sbin/hermes-rescate-gpu /etc/systemd/system/hermes-rescate-gpu.*
  echo "=== FIN"
} > "$out" 2>&1
chmod 644 "$out"; chown antonio:antonio "$out"
cat "$out"
