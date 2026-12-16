#!/usr/bin/env python3
"""Puente del cron: ejecuta el orquestador de mensajes semanales del disco compartido.

El cron de Hermes solo admite scripts dentro de ~/.hermes/scripts/, así que este puente
lanza el orquestador compartido (una sola copia para Linux y Windows):
    <comun>/mensajes-semanal/mensajes-semanal.py

Antes de ejecutarlo espera a que el disco compartido esté montado (hasta 60 s) y, si no
aparece, dice por qué en el aviso de fallo: en el arranque el automontaje puede no haber
resuelto todavía, y ese caso no es un fallo del envío (13/12/2026).
"""
import os
import runpy
import subprocess
import sys
import time

MARCADOR = ".hermes-sync"
RUTA_LINUX = "/mnt/seagate"
# Cuánto se espera a que aparezca la carpeta compartida antes de avisar de un fallo.
ESPERA_MAX_S = float(os.environ.get("MENSAJES_SEMANAL_ESPERA", "60"))
INTERVALO_S = 10

# El intérprete con el que corre el cron puede no traer websocket-client (CDP). Si falta,
# relanzarse con el del sistema; si no, el job sale con código 1 y el aviso de error llega
# a Telegram con un traceback que parece un fallo del envío.
try:
    import websocket  # noqa: F401
except ModuleNotFoundError:
    if sys.executable != "/usr/bin/python3" and os.path.exists("/usr/bin/python3"):
        os.execv("/usr/bin/python3", ["/usr/bin/python3", os.path.abspath(__file__)] + sys.argv[1:])
    raise


def carpeta_compartida():
    candidatos = [os.path.join(RUTA_LINUX, "HermesSync"), os.path.expanduser("~/HermesSync")]
    candidatos += [f"{L}:\\HermesSync" for L in "DEFGHIJKLMNOPQRSTUVWXYZ"]
    for base in candidatos:
        try:
            if os.path.exists(os.path.join(base, MARCADOR)):
                return base
        except OSError:
            continue
    return None


def _systemctl(*args, timeout_=5):
    try:
        r = subprocess.run(["systemctl", *args], capture_output=True, text=True, timeout=timeout_)
        return (r.stdout or "").strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def _volumen_sucio_cuando():
    """Hora (HH:MM) del último «volume is dirty» del kernel en este arranque, o cadena vacía.

    Se enseña la hora a propósito: si el aviso es de otro momento, no sirve para explicar
    lo que acaba de pasar.
    """
    try:
        r = subprocess.run(
            ["journalctl", "-k", "-b", "--no-pager", "-n", "1", "-o", "short-iso",
             "-g", "volume is dirty"],
            capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return ""
    linea = (r.stdout or "").strip()
    if not linea:
        return ""
    # «2026-12-13T13:25:49+0100 cachyos kernel: ntfs3(sdd1): volume is dirty…»
    try:
        return linea.split("T", 1)[1][:5]
    except IndexError:
        return "?"


def diagnostico_disco(ruta=RUTA_LINUX):
    """Por qué falta la carpeta compartida, en una línea. Nunca lanza excepciones.

    Si no puede consultar systemd o el journal, devuelve lo que sepa y sigue: el objetivo
    es que el aviso diga qué arreglar, no solo «no encuentro la carpeta».
    """
    pistas = []
    try:
        montado = os.path.ismount(ruta)
    except OSError:
        montado = False
    if montado:
        pistas.append(f"{ruta} está montado pero sin el marcador {MARCADOR}")
    else:
        pistas.append(f"{ruta} no está montado")
        estado = _systemctl("show", "-p", "ActiveState", "--value", "mnt-seagate.automount")
        if estado and estado != "active":
            pistas.append(f"la unidad de automontaje está {estado} "
                          "(systemd se rinde tras varios intentos seguidos)")
        cuando = _volumen_sucio_cuando()
        if cuando:
            pistas.append(
                f"el kernel rechazó el NTFS porque llegó sucio ({cuando}): ntfsfix -d /dev/sdd1, "
                "systemctl reset-failed mnt-seagate.mount mnt-seagate.automount, montar, "
                "y chkdsk /f desde Windows (Inicio rápido)")
    return "; ".join(pistas) or "sin diagnóstico disponible"


def esperar_carpeta_compartida():
    """La carpeta compartida, esperando a que el disco termine de montarse.

    Cada intento toca la ruta, que es lo que dispara el automontaje. No se monta por
    nuestra cuenta: hace falta root y, si el volumen llega sucio, montarlo a mano sería
    montarlo sin la protección del kernel.
    """
    limite = time.monotonic() + max(0.0, ESPERA_MAX_S)
    while True:
        comun = carpeta_compartida()
        if comun:
            return comun
        if time.monotonic() >= limite:
            return None
        time.sleep(INTERVALO_S)


comun = esperar_carpeta_compartida()
if not comun:
    print(f"ERROR: no encuentro la carpeta compartida del dual boot ({diagnostico_disco()})",
          file=sys.stderr)
    sys.exit(1)

orquestador = os.path.join(comun, "mensajes-semanal", "mensajes-semanal.py")
if not os.path.exists(orquestador):
    print(f"ERROR: no encuentro el orquestador en {orquestador}", file=sys.stderr)
    sys.exit(1)

sys.argv = [orquestador] + sys.argv[1:]
try:
    runpy.run_path(orquestador, run_name="__main__")
except SystemExit:
    raise
except Exception as exc:  # noqa: BLE001 - se convierte en aviso legible, no en traceback
    import traceback
    from datetime import datetime

    traza = traceback.format_exc()
    destino = os.path.expanduser("~/.hermes/logs/mensajes-semanal-errores.log")
    try:
        os.makedirs(os.path.dirname(destino), exist_ok=True)
        with open(destino, "a", encoding="utf-8") as f:
            f.write(f"\n=== {datetime.now():%d/%m/%Y %H:%M:%S} ===\n{traza}")
    except OSError:
        pass
    print(f"⚠️ Mensajes semanales: la pasada ha fallado ({type(exc).__name__}: {exc}). "
          "Se reintenta en la próxima hora y a las 20:45 hay una pasada de última hora.")
    sys.exit(0)
