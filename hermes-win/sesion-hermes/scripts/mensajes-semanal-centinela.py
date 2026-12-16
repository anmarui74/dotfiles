#!/usr/bin/env python3
"""Centinela del envío semanal: última oportunidad dentro de la ventana (20:45).

Qué hace:
  1. Si el plan de esta semana ya está completo (WhatsApp y SMS), calla y sale.
  2. Si el día planificado ya llegó (o no hay plan), fuerza el envío con `--ahora` usando
     el python del perfil de Hermes, que sí trae websocket-client.
  3. Si la pasada normal hubiera fallado, este envío la sustituye y avisa por Telegram.
  4. Si tampoco puede, suelta un aviso claro (sin traceback) para que se arregle a mano.

Uso:
  mensajes-semanal-centinela.py            # modo real
  mensajes-semanal-centinela.py --simular  # no envía, cuenta lo que haría

Variables para probar con estados falsos: MENSAJES_SEMANAL_ESTADO, MENSAJES_SEMANAL_ORQUESTADOR
"""
import glob
import json
import os
import subprocess
import sys
import time
from datetime import date, datetime

MARCADOR = ".hermes-sync"
# Misma espera que el puente (y que Linux): al arrancar la letra del disco puede tardar en
# aparecer, y eso no es un fallo del envío (13/12/2026).
ESPERA_MAX_S = float(os.environ.get("MENSAJES_SEMANAL_ESPERA", "60"))
INTERVALO_S = 10
SIMULAR = "--simular" in sys.argv[1:]
PERFIL = os.path.join(os.environ.get("LOCALAPPDATA") or os.path.expanduser("~"), "hermes")


def tiene_websocket(exe):
    if not exe or not os.path.exists(exe):
        return False
    try:
        r = subprocess.run([exe, "-c", "import websocket"], capture_output=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return False
    return r.returncode == 0


def python_valido():
    if tiene_websocket(sys.executable):
        return sys.executable
    for exe in sorted(glob.glob(os.path.join(PERFIL, "tools", "python-*", "python.exe")),
                      reverse=True):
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
    except Exception:  # noqa: BLE001 - es un diagnóstico: nunca debe romper el centinela
        return ""


def diagnostico_disco():
    """Por qué falta la carpeta compartida, en una línea. Nunca lanza excepciones.

    Equivalente al de Linux, con lo que se puede mirar en Windows sin ser administrador:
    unidades accesibles con su etiqueta, y si alguna tiene `HermesSync` sin el marcador.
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
        if etiqueta:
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
    """La carpeta compartida, esperando a que el disco termine de aparecer."""
    limite = time.monotonic() + max(0.0, ESPERA_MAX_S)
    while True:
        comun = carpeta_compartida()
        if comun:
            return comun
        if time.monotonic() >= limite:
            return None
        time.sleep(INTERVALO_S)


def canales_del_plan(orquestador, plan):
    """Canales que este plan tiene que tocar, leídos de canales_de() del orquestador."""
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
    exe = python_valido()
    if not exe:
        print("⚠️ Mensajes semanales: ningún python del equipo puede importar websocket-client; "
              "el envío de última hora no puede salir.")
        return 0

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
    # arranque este script se ejecuta a cualquier hora del día.
    if plan:
        try:
            hora_plan = int(plan.get("hora") or 0)
        except (TypeError, ValueError):
            hora_plan = 0
        if datetime.now().hour < hora_plan:
            return 0

    # Y tampoco DESPUÉS de la ventana: a esas horas no se lanzan los navegadores; el orquestador
    # recoloca el plan en el día siguiente.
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

    orden = [exe, orquestador, "--ahora"] + (["--simular"] if SIMULAR else [])
    try:
        r = subprocess.run(orden, capture_output=True, text=True, encoding="utf-8",
                           errors="replace", timeout=900)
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
