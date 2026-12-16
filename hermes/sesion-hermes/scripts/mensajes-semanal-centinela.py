#!/usr/bin/env python3
"""Centinela del envío semanal: última oportunidad dentro de la ventana (20:45).

Qué hace:
  1. Si el plan de esta semana ya está completo (WhatsApp y SMS), calla y sale.
  2. Si el día planificado ya llegó (o no hay plan), fuerza el envío con `--ahora` usando
     /usr/bin/python3, que sí trae websocket-client.
  3. Si la pasada normal hubiera fallado, este envío la sustituye y avisa por Telegram.
  4. Si tampoco puede, suelta un aviso claro (sin traceback) para que se arregle a mano.

Uso:
  mensajes-semanal-centinela.py            # modo real
  mensajes-semanal-centinela.py --simular  # no envía, cuenta lo que haría
"""
import json
import os
import subprocess
import sys
import time
from datetime import date, datetime

MARCADOR = ".hermes-sync"
RUTA_LINUX = "/mnt/seagate"
# Cuánto se espera a que el disco compartido esté montado antes de avisar (ver el puente).
ESPERA_MAX_S = float(os.environ.get("MENSAJES_SEMANAL_ESPERA", "60"))
INTERVALO_S = 10
SIMULAR = "--simular" in sys.argv[1:]

# El intérprete con el que corre el cron puede no traer websocket-client.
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
    """Hora (HH:MM) del último «volume is dirty» del kernel en este arranque, o cadena vacía."""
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
    try:
        return linea.split("T", 1)[1][:5]
    except IndexError:
        return "?"


def diagnostico_disco(ruta=RUTA_LINUX):
    """Por qué falta la carpeta compartida, en una línea. Nunca lanza excepciones."""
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
    """La carpeta compartida, esperando a que el disco termine de montarse."""
    limite = time.monotonic() + max(0.0, ESPERA_MAX_S)
    while True:
        comun = carpeta_compartida()
        if comun:
            return comun
        if time.monotonic() >= limite:
            return None
        time.sleep(INTERVALO_S)


def canales_del_plan(orquestador, plan):
    """Canales que este plan tiene que tocar, leídos de `canales_de()` del orquestador.

    Es la única fuente de verdad: con el WhatsApp de Alicia cerrado (`WHATSAPP_CERRADO`) el
    semanal solo lleva SMS, y una fecha señalada puede llevar correo. Tener aquí
    ("whatsapp", "sms") escrito a mano hacía que el centinela avisara TODAS las noches de que
    «whatsapp sin hacer» —un canal que ya no existe en el plan— y que el aviso se repitiera
    aunque la semana estuviera enviada (fallo del 28/11/2026, tras el envío del 27/11).
    """
    if not plan:
        return []
    try:
        import importlib.util
        spec = importlib.util.spec_from_file_location("mensajes_semanal_orquestador", orquestador)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return list(mod.canales_de(plan))
    except Exception:
        # Sin poder consultar al orquestador, solo se exige lo que el plan trae de verdad.
        return [k for k in ("whatsapp", "sms", "correo") if k in plan]


def salir_si_todo_hecho(plan, semana, orquestador):
    if plan and plan.get("semana") == semana \
            and all(plan.get(c, {}).get("hecho") for c in canales_del_plan(orquestador, plan)):
        return True
    return False


def main():
    # Permite probar con un estado de mentira sin tocar el real.
    ruta_estado = os.environ.get("MENSAJES_SEMANAL_ESTADO")
    comun = None if ruta_estado else esperar_carpeta_compartida()
    if not ruta_estado:
        if not comun:
            print("⚠️ Mensajes semanales: no encuentro la carpeta compartida del dual boot "
                  f"({diagnostico_disco()}); no puedo comprobar el envío de esta semana.")
            return 0
        ruta_estado = os.path.join(comun, "mensajes-semanal", "estado.json")
    orquestador = os.environ.get("MENSAJES_SEMANAL_ORQUESTADOR") or os.path.join(
        comun or "", "mensajes-semanal", "mensajes-semanal.py")

    try:
        with open(ruta_estado, encoding="utf-8") as f:
            estado = json.load(f)
    except OSError as exc:
        print(f"⚠️ Mensajes semanales: no puedo leer el estado ({exc.strerror}); "
              "no se ha comprobado el envío de esta semana.")
        return 0

    hoy = date.today()
    semana = f"{hoy.isocalendar()[0]}-W{hoy.isocalendar()[1]:02d}"
    plan = estado.get("plan")

    if salir_si_todo_hecho(plan, semana, orquestador):
        return 0                                    # nada que hacer: silencio

    # Si la fecha planificada aún no ha llegado (aunque sea de la semana siguiente), no se adelanta.
    if plan and str(plan.get("dia", "")) > hoy.isoformat():
        return 0

    # Tampoco se adelanta a la HORA del plan: en las pasadas de recuperación (catch-up) tras un
    # arranque este script se ejecuta a cualquier hora del día. El 18/11/2026 forzó el envío a
    # las 15:48 cuando el plan era a las 19:00.
    if plan:
        try:
            hora_plan = int(plan.get("hora") or 0)
        except (TypeError, ValueError):
            hora_plan = 0
        if datetime.now().hour < hora_plan:
            return 0

    # Y tampoco DESPUÉS de la ventana: a esas horas el centinela no debe lanzar los navegadores;
    # el orquestador recolocará el plan en el día siguiente (decisión de Antonio, 18/11/2026).
    if plan:
        try:
            fin = int((plan.get("ventana") or [16, 21])[1])
        except (TypeError, ValueError, IndexError):
            fin = 21
        if datetime.now().hour > fin:
            return 0

    if not os.path.exists(orquestador):
        print(f"⚠️ Mensajes semanales: no encuentro el orquestador en {orquestador}.")
        return 0

    orden = ["/usr/bin/python3", orquestador, "--ahora"] + (["--simular"] if SIMULAR else [])
    try:
        r = subprocess.run(orden, capture_output=True, text=True, timeout=900)
    except subprocess.TimeoutExpired:
        print("⚠️ Mensajes semanales: el envío de última hora se quedó colgado (15 min) "
              "y no se ha podido completar.")
        return 0

    salida = (r.stdout or "").strip()
    if r.returncode != 0:
        lineas = [l for l in (r.stderr or "").strip().splitlines() if l.strip()]
        motivo = lineas[-1][:300] if lineas else f"código de salida {r.returncode}"
        print("⚠️ Mensajes semanales: el envío de última hora tampoco ha salido "
              f"({motivo}). Esta semana no se ha enviado; hay que arreglarlo a mano.")
        return 0

    if salida:
        etiqueta = "⏰ Prueba simulada" if SIMULAR else "⏰ Envío de última hora (la pasada normal no lo hizo)"
        print(f"{etiqueta}:\n{salida}")
    else:
        # El orquestador no dijo nada: releer el estado para contar la verdad.
        try:
            with open(ruta_estado, encoding="utf-8") as f:
                nuevo = json.load(f).get("plan") or {}
        except OSError:
            nuevo = {}
        faltan = [k for k in canales_del_plan(orquestador, nuevo)
                  if not nuevo.get(k, {}).get("hecho")]
        if faltan:
            print("⚠️ Mensajes semanales: la pasada de última hora no ha enviado "
                  f"({', '.join(faltan)} sin hacer) y no ha dado motivo. Revisar el log.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
