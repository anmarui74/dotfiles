#!/usr/bin/env python3
"""Puente del cron: ejecuta el orquestador de mensajes semanales del disco compartido.

El cron de Hermes solo admite scripts dentro de <perfil>/scripts/, así que este puente
lanza el orquestador compartido (una sola copia para Linux y Windows):
    <comun>/mensajes-semanal/mensajes-semanal.py

Dos protecciones aprendidas el 23/10/2026 (las mismas que en Linux):
  * El intérprete con el que corre el cron puede no traer websocket-client (CDP), que es
    lo que usa el envío por WhatsApp. Si falta, este puente se relanza con el python de
    %LOCALAPPDATA%\\hermes\\tools, que sí lo tiene.
  * Si el orquestador revienta, no se suelta el traceback a Telegram: se guarda en
    <perfil>/logs/mensajes-semanal-errores.log y se avisa en una línea.
"""
import glob
import os
import subprocess
import sys
import time

MARCADOR = ".hermes-sync"
# Cuánto se espera a que aparezca la carpeta compartida antes de avisar de un fallo. Al arrancar,
# Windows puede tardar unos segundos en asignar la letra al disco; eso no es un fallo del envío
# (13/12/2026). Mismo nombre y misma variable que en el puente de Linux.
ESPERA_MAX_S = float(os.environ.get("MENSAJES_SEMANAL_ESPERA", "60"))
INTERVALO_S = 10
PERFIL = os.path.join(os.environ.get("LOCALAPPDATA") or os.path.expanduser("~"), "hermes")
LOG = os.path.join(PERFIL, "logs", "mensajes-semanal-errores.log")


def tiene_websocket(exe):
    """True si ese intérprete puede importar websocket-client."""
    if not exe or not os.path.exists(exe):
        return False
    try:
        r = subprocess.run([exe, "-c", "import websocket"], capture_output=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return False
    return r.returncode == 0


def python_valido():
    """El actual si sirve; si no, el python de tools del perfil de Hermes."""
    if tiene_websocket(sys.executable):
        return sys.executable
    candidatos = sorted(glob.glob(os.path.join(PERFIL, "tools", "python-*", "python.exe")),
                        reverse=True)
    for exe in candidatos:
        if tiene_websocket(exe):
            return exe
    return None


def carpeta_compartida():
    candidatos = ["/mnt/seagate/HermesSync", os.path.expanduser("~/HermesSync")]
    candidatos += [f"{L}:\\HermesSync" for L in "DEFGHIJKLMNOPQRSTUVWXYZ"]
    for base in candidatos:
        try:
            if os.path.exists(os.path.join(base, MARCADOR)):
                return base
        except OSError:
            continue
    return None


def _etiqueta_volumen(raiz):
    """Etiqueta del volumen (p. ej. «SEAGATE») o cadena vacía. Sin admin ni subprocess."""
    try:
        import ctypes

        buf = ctypes.create_unicode_buffer(261)
        ok = ctypes.windll.kernel32.GetVolumeInformationW(
            ctypes.c_wchar_p(raiz), buf, 261, None, None, None, None, 0)
        return buf.value if ok else ""
    except Exception:  # noqa: BLE001 - es un diagnóstico: nunca debe romper el puente
        return ""


def diagnostico_disco():
    """Por qué falta la carpeta compartida, en una línea. Nunca lanza excepciones.

    En Windows no hay `journalctl` ni `systemctl`, así que se dice lo que sí se puede mirar sin
    ser administrador: qué unidades tienen raíz accesible (con su etiqueta) y si alguna tiene
    `HermesSync` sin el marcador. Con eso se distingue «el Seagate no está montado o perdió la
    letra» de «está ahí y falta el marcador», que es lo que hace falta para arreglarlo.
    """
    pistas = []
    presentes = []
    con_marcador = []
    hay_seagate = False
    for letra in "DEFGHIJKLMNOPQRSTUVWXYZ":
        raiz = f"{letra}:\\"
        try:
            if not os.path.exists(raiz):
                continue
        except OSError:
            continue
        etiqueta = _etiqueta_volumen(raiz)
        if etiqueta.upper() == "SEAGATE":
            hay_seagate = True
            presentes.append(f"{etiqueta}({letra}:)")
        elif etiqueta:
            presentes.append(f"{etiqueta}({letra}:)")
        try:
            carpeta = os.path.join(raiz, "HermesSync")
            if os.path.exists(carpeta):
                if os.path.exists(os.path.join(carpeta, MARCADOR)):
                    con_marcador.append(raiz)
                else:
                    pistas.append(f"{raiz}HermesSync existe pero no tiene el marcador {MARCADOR}")
        except OSError:
            pass
    if not pistas:
        if con_marcador:
            pistas.append("la carpeta compartida está en " + ", ".join(con_marcador)
                          + " pero no se ha podido usar (permisos o volumen recién montado)")
        else:
            pistas.append("ninguna unidad accesible tiene la carpeta HermesSync "
                          f"con el marcador {MARCADOR}")
    if not hay_seagate:
        pistas.append("la unidad con etiqueta SEAGATE no está montada (sin letra, desconectada "
                      "o con la letra cambiada)")
    if presentes:
        pistas.append("unidades presentes: " + ", ".join(sorted(presentes)))
    return "; ".join(pistas)


def esperar_carpeta_compartida():
    """La carpeta compartida, esperando a que el disco termine de aparecer.

    Con Windows no hay automontaje que disparar: se reintenta por si el arranque aún no ha
    asignado la letra. No se monta nada; si el volumen no está, no aparece por esperar.
    """
    limite = time.monotonic() + max(0.0, ESPERA_MAX_S)
    while True:
        comun = carpeta_compartida()
        if comun:
            return comun
        if time.monotonic() >= limite:
            return None
        time.sleep(INTERVALO_S)


def main():
    exe = python_valido()
    if not exe:
        print("⚠️ Mensajes semanales: ningún python del equipo puede importar websocket-client; "
              "el envío por WhatsApp no puede salir. Hay que instalarlo.")
        return 0

    # Relanzarse una sola vez con el intérprete bueno (nunca en bucle).
    if os.path.normcase(exe) != os.path.normcase(sys.executable):
        return subprocess.call([exe, os.path.abspath(__file__)] + sys.argv[1:])

    comun = esperar_carpeta_compartida()
    if not comun:
        print(f"⚠️ Mensajes semanales: no encuentro la carpeta compartida del dual boot "
              f"({diagnostico_disco()}).")
        return 0

    orquestador = os.path.join(comun, "mensajes-semanal", "mensajes-semanal.py")
    if not os.path.exists(orquestador):
        print(f"⚠️ Mensajes semanales: no encuentro el orquestador en {orquestador}.")
        return 0

    sys.argv = [orquestador] + sys.argv[1:]
    import runpy
    try:
        runpy.run_path(orquestador, run_name="__main__")
    except SystemExit:
        raise
    except Exception as exc:  # noqa: BLE001 - se convierte en aviso legible, no en traceback
        import traceback
        from datetime import datetime

        traza = traceback.format_exc()
        try:
            os.makedirs(os.path.dirname(LOG), exist_ok=True)
            with open(LOG, "a", encoding="utf-8") as f:
                f.write(f"\n=== {datetime.now():%d/%m/%Y %H:%M:%S} ===\n{traza}")
        except OSError:
            pass
        print(f"⚠️ Mensajes semanales: la pasada ha fallado ({type(exc).__name__}: {exc}). "
              "Se reintenta en la próxima hora y a las 20:45 hay una pasada de última hora.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
