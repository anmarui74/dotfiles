#!/usr/bin/python3
"""Rescate automatico de la GPU en Linux (espejo del hermes-rescate-gpu-win.ps1).

Cuando la tarjeta se cae del bus PCIe (Xid 79, "GPU has fallen off the bus") el
escritorio se queda en negro y no hay nadie delante para pulsar nada. Este script
corre como root desde un timer de systemd cada minuto y, si confirma la caida,
intenta recuperarla sin reiniciar y, si no lo consigue, reinicia el equipo de
forma ordenada.

Secuencia, de menos a mas invasiva:
  1. nvidia-smi -r                     reset por software
  2. remove + rescan del dispositivo   re-enumera el bus PCIe
  3. systemctl reboot                  ordenado, con red de seguridad forzada a los 120 s

Solo actua tras N fallos consecutivos de nvidia-smi Y confirmacion (dispositivo
ausente del arbol PCI, AER en 0xffffffff, Xid en los ultimos 10 min, o MINUTOS_PARA_CONFIRMAR
minutos seguidos sin respuesta: lo ultimo cubre un dispositivo que sigue enumerado pero muerto).
Un fallo suelto no hace nada. Freno antibucle: 3 reinicios por hora como maximo.

Uso:
    hermes-rescate-gpu --modo rescate     (por defecto; lo normal en el timer)
    hermes-rescate-gpu --modo observar    dice que haria, sin tocar nada
    hermes-rescate-gpu --modo comprobar   un chequeo y sale
    hermes-rescate-gpu --modo aviso       manda un mensaje de prueba a Telegram
    --simular                             recorre la secuencia sin ejecutar nada
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta

GPU_PCI = "0000:01:00.0"
DIR_ESTADO = "/var/lib/hermes-rescate-gpu"
LOG = "/var/log/hermes-rescate-gpu.log"
CANAL = "/mnt/seagate/HermesSync/diagnostico-gpu/vigia-linux"
ENV_HERMES = "/home/antonio/.hermes/.env"
NVSMI = "/usr/sbin/nvidia-smi"

FORZAR_PCI = False
FALLOS_NECESARIOS = 3
# Si nvidia-smi lleva este tiempo sin responder, la caida se da por confirmada aunque el
# dispositivo siga en el arbol PCI y no haya Xid. Leccion del 10/12/2026 en Windows: alli el
# PnP seguia en OK, el rescate se abstuvo 31 veces seguidas y hubo que apagar a boton.
MINUTOS_PARA_CONFIRMAR = 5
CUENTA_ATRAS = 10          # segundos hasta el reboot ordenado
REINICIOS_MAX = 3          # por ventana
VENTANA_MIN = 60
FORZAR_FALLO = False       # solo para pruebas (--forzar-fallo)
SIMULAR = False            # --simular: recorre la secuencia sin ejecutar nada
DIR_ACTUAL = DIR_ESTADO    # directorio de estado en uso (--dir-estado en pruebas)


def anotar(msg: str) -> None:
    linea = datetime.now().strftime("%Y-%m-%d %H:%M:%S") + "  " + msg
    try:
        with open(LOG, "a", encoding="utf-8") as fh:
            fh.write(linea + "\n")
            fh.flush()
    except OSError:
        pass


def leer_env(nombre: str) -> str:
    try:
        with open(ENV_HERMES, "r", encoding="utf-8", errors="replace") as fh:
            for ln in fh:
                if ln.startswith(nombre + "="):
                    return ln.split("=", 1)[1].strip().strip('"').strip("'")
    except OSError:
        pass
    return ""


def enviar_telegram(texto: str) -> bool:
    token = leer_env("TELEGRAM_BOT_TOKEN")
    chat = leer_env("TELEGRAM_HOME_CHANNEL") or leer_env("TELEGRAM_ALLOWED_USERS")
    if not token or not chat:
        return False
    chat = chat.split(",")[0].strip()
    datos = urllib.parse.urlencode({"chat_id": chat, "text": texto,
                                    "disable_web_page_preview": "true"}).encode()
    try:
        req = urllib.request.Request(
            "https://api.telegram.org/bot" + token + "/sendMessage", data=datos)
        with urllib.request.urlopen(req, timeout=10) as r:
            cuerpo = json.loads(r.read().decode("utf-8", "replace"))
        return bool(cuerpo.get("ok"))
    except Exception:
        return False


def avisar(texto: str) -> None:
    if SIMULAR:
        anotar("rescate: [SIMULADO] aviso telegram: " + texto)
        return
    for intento in (1, 2):
        if enviar_telegram(texto):
            anotar("aviso telegram: enviado")
            return
        if intento == 1:
            time.sleep(3)
    anotar("aviso telegram: NO se pudo enviar (sin red o token)")


def ejecutar(cmd: list[str], timeout: int) -> tuple[bool, str]:
    """Ejecuta con tope de tiempo. Devuelve (ok, salida_recortada)."""
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        salida = (p.stdout or "") + (p.stderr or "")
        return (p.returncode == 0, " ".join(salida.split())[:300])
    except subprocess.TimeoutExpired:
        return (False, f"sin respuesta en {timeout} s")
    except OSError as exc:
        return (False, f"no se pudo lanzar: {exc}")


def gpu_responde() -> str | None:
    if FORZAR_FALLO:
        return None
    if not os.path.exists(NVSMI):
        return None
    ok, salida = ejecutar([NVSMI, "--query-gpu=pstate,pcie.link.gen.current,"
                           "pcie.link.width.current,power.draw,temperature.gpu",
                           "--format=csv,noheader,nounits"], 12)
    if not ok or not salida.strip():
        return None
    return salida.strip()


def estado_pci() -> str:
    if FORZAR_PCI:
        return "DESAPARECIDA"
    ruta = "/sys/bus/pci/devices/" + GPU_PCI
    if not os.path.isdir(ruta):
        return "DESAPARECIDA"
    for campo in ("aer_dev_correctable", "aer_dev_fatal"):
        try:
            with open(os.path.join(ruta, campo), "r") as fh:
                if "ffffffff" in fh.read().lower():
                    return "AER_FFFF"
        except OSError:
            pass
    try:
        with open(os.path.join(ruta, "current_link_width"), "r") as fh:
            if fh.read().strip() in ("0", "63"):
                return "ENLACE_ROTO"
    except OSError:
        pass
    return "OK"


def hay_xid_reciente() -> bool:
    if FORZAR_PCI:
        return True
    ok, salida = ejecutar(["journalctl", "-k", "--since", "-10min", "--no-pager"], 20)
    return ("NVRM: Xid" in salida) or ("fallen off the bus" in salida)


def leer_estado() -> dict:
    try:
        with open(os.path.join(DIR_ACTUAL, "estado.json"), "r", encoding="utf-8") as fh:
            d = json.load(fh)
        return {"fallos": int(d.get("fallos", 0)),
                "primer_fallo": str(d.get("primer_fallo", "")),
                "reinicios": int(d.get("reinicios", 0)),
                "primer_reinicio": str(d.get("primer_reinicio", "")),
                "ultima_accion": str(d.get("ultima_accion", "")),
                "ultima_hora": str(d.get("ultima_hora", ""))}
    except (OSError, ValueError):
        return {"fallos": 0, "primer_fallo": "", "reinicios": 0, "primer_reinicio": "",
                "ultima_accion": "", "ultima_hora": ""}


def guardar_estado(e: dict) -> None:
    try:
        with open(os.path.join(DIR_ACTUAL, "estado.json"), "w", encoding="utf-8") as fh:
            json.dump(e, fh, ensure_ascii=False)
    except OSError:
        pass


def copiar_al_canal() -> None:
    try:
        os.makedirs(CANAL, exist_ok=True)
        shutil.copy2(LOG, os.path.join(CANAL, "rescate-gpu.txt"))
    except OSError:
        pass


def main() -> int:
    global LOG, FORZAR_FALLO, FORZAR_PCI, SIMULAR, DIR_ACTUAL
    ap = argparse.ArgumentParser()
    ap.add_argument("--modo", default="rescate",
                    choices=["rescate", "observar", "comprobar", "aviso"])
    ap.add_argument("--simular", action="store_true")
    ap.add_argument("--fallos", type=int, default=FALLOS_NECESARIOS)
    ap.add_argument("--minutos-confirmar", type=int, default=MINUTOS_PARA_CONFIRMAR)
    ap.add_argument("--sin-reinicio", action="store_true")
    ap.add_argument("--dir-estado", default=DIR_ESTADO)
    ap.add_argument("--log", default=LOG)
    ap.add_argument("--forzar-fallo", action="store_true",
                    help="solo pruebas: simula que nvidia-smi no responde")
    ap.add_argument("--forzar-pci", action="store_true",
                    help="solo pruebas: simula dispositivo ausente del arbol PCI y Xid")
    args = ap.parse_args()
    LOG = args.log
    FORZAR_FALLO = bool(args.forzar_fallo)
    FORZAR_PCI = bool(args.forzar_pci)
    SIMULAR = bool(args.simular)

    dir_estado = args.dir_estado
    DIR_ACTUAL = dir_estado
    try:
        os.makedirs(dir_estado, mode=0o755, exist_ok=True)
    except OSError:
        return 0

    # Instancia unica: si otra ejecucion esta en marcha, salir sin tocar nada.
    try:
        lock = open(os.path.join(dir_estado, "rescate.lock"), "w")
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return 0

    try:
        with open(os.path.join(dir_estado, "latido.txt"), "w", encoding="utf-8") as fh:
            fh.write(datetime.now().strftime("%Y-%m-%d %H:%M:%S"))
    except OSError:
        pass

    if args.modo == "aviso":
        ok = enviar_telegram("Hermes (Linux): prueba de aviso a Telegram. Si lees esto, "
                             "los avisos de caida y reinicio de GPU llegaran. Hora: "
                             + datetime.now().strftime("%d/%m/%Y %H:%M:%S") + ".")
        anotar("prueba de aviso: " + ("enviado" if ok else "FALLO"))
        return 0 if ok else 1

    estado = leer_estado()
    ahora = datetime.now()
    ahora_txt = ahora.strftime("%Y-%m-%d %H:%M:%S")

    # No hay nada que hacer si el equipo ya se esta apagando.
    ok_sh, sal_sh = ejecutar(["systemctl", "is-system-running"], 10)
    if sal_sh.strip() == "stopping":
        anotar("rescate: apagado en curso, no se hace nada")
        return 0

    resp = gpu_responde()
    if resp is not None:
        if estado["fallos"] > 0:
            anotar(f"rescate: la GPU RESPONDE de nuevo tras {estado['fallos']} fallo(s): {resp}")
            estado.update(primer_fallo="", fallos=0, ultima_accion="recuperada sola", ultima_hora=ahora_txt)
            guardar_estado(estado)
        if args.modo == "observar":
            anotar("observar: GPU responde: " + resp)
        return 0

    estado["fallos"] += 1
    if estado["fallos"] == 1:
        estado["primer_fallo"] = ahora_txt
    guardar_estado(estado)
    anotar(f"rescate: nvidia-smi sin respuesta (fallo {estado['fallos']}, umbral {args.fallos})")

    if args.modo == "comprobar":
        return 0
    if estado["fallos"] < args.fallos:
        return 0

    pci = estado_pci()
    xid = hay_xid_reciente()
    min_sin = 0
    if estado.get("primer_fallo"):
        try:
            desde = datetime.strptime(estado["primer_fallo"], "%Y-%m-%d %H:%M:%S")
            min_sin = int((ahora - desde).total_seconds() // 60)
        except ValueError:
            min_sin = 0
    anotar(f"rescate: confirmacion -> PCI {pci} / Xid reciente {xid} / {min_sin} min sin responder")

    if args.modo == "observar":
        anotar("observar: aqui empezaria el rescate")
        return 0

    if pci == "OK" and not xid:
        if min_sin < args.minutos_confirmar:
            anotar(f"rescate: aun sin confirmacion ({min_sin} de {args.minutos_confirmar} min "
                   "sin responder); se reintenta al siguiente minuto")
            return 0
        anotar(f"rescate: CONFIRMADA por tiempo ({min_sin} min sin responder, PCI enganoso en OK); se actua")
    else:
        anotar("rescate: CONFIRMADA por estado del dispositivo o por Xid")

    avisar("[AVISO] Hermes (Linux): la GPU ha dejado de responder (caida del bus). "
           "Rescate automatico en marcha; no hay que hacer nada. Hora: " + ahora_txt + ".")

    # 1) reset por software
    anotar("rescate: paso 1 -> nvidia-smi -r")
    if args.simular:
        anotar("rescate: [SIMULADO] no se ejecuta el reset")
    else:
        ok, sal = ejecutar([NVSMI, "-r"], 45)
        anotar(f"rescate: gpu-reset ok={ok} {sal}")
    time.sleep(10)
    if gpu_responde() is not None:
        anotar("rescate: RECUPERADA por reset (sin reiniciar)")
        estado.update(primer_fallo="", fallos=0, ultima_accion="nvidia-smi -r", ultima_hora=ahora_txt)
        guardar_estado(estado)
        avisar("[OK] Hermes (Linux): GPU recuperada SIN reiniciar (reset). Hora: " + ahora_txt + ".")
        return 0

    # 2) quitar del bus y re-enumerar
    ruta = "/sys/bus/pci/devices/" + GPU_PCI
    anotar("rescate: paso 2 -> remove + rescan de " + GPU_PCI)
    if args.simular:
        anotar("rescate: [SIMULADO] no se toca el bus PCIe")
    else:
        if os.path.isdir(ruta):
            ok, sal = ejecutar(["timeout", "10", "sh", "-c", f"echo 1 > {ruta}/remove"], 15)
            anotar(f"rescate: remove ok={ok} {sal}")
        time.sleep(2)
        ok, sal = ejecutar(["timeout", "20", "sh", "-c", "echo 1 > /sys/bus/pci/rescan"], 25)
        anotar(f"rescate: rescan ok={ok} {sal}")
    time.sleep(10)
    if gpu_responde() is not None:
        anotar("rescate: RECUPERADA por re-enumeracion (sin reiniciar)")
        estado.update(primer_fallo="", fallos=0, ultima_accion="remove+rescan", ultima_hora=ahora_txt)
        guardar_estado(estado)
        avisar("[OK] Hermes (Linux): GPU recuperada SIN reiniciar (re-enumeracion del bus). "
               "Hora: " + ahora_txt + ".")
        return 0

    # 3) reinicio ordenado, con red de seguridad forzada
    if args.sin_reinicio:
        anotar("rescate: la GPU sigue sin responder; reinicio desactivado (--sin-reinicio)")
        return 1

    primer = None
    if estado["primer_reinicio"]:
        try:
            primer = datetime.strptime(estado["primer_reinicio"], "%Y-%m-%d %H:%M:%S")
        except ValueError:
            primer = None
    if primer is None or (ahora - primer) > timedelta(minutes=VENTANA_MIN):
        primer = ahora
        estado["reinicios"] = 0
    if estado["reinicios"] >= REINICIOS_MAX:
        anotar(f"rescate: BUCLE detectado ({estado['reinicios']} reinicios desde "
               f"{estado['primer_reinicio']}); no se reinicia mas. Hace falta intervencion manual.")
        estado.update(ultima_accion="bucle: sin reiniciar", ultima_hora=ahora_txt)
        guardar_estado(estado)
        avisar("[STOP] Hermes (Linux): 3 reinicios automaticos en una hora por el fallo de GPU. "
               "Dejo de reiniciar para no entrar en bucle; hace falta que intervengas tu. "
               "Hora: " + ahora_txt + ".")
        return 2

    anotar(f"rescate: la GPU sigue sin responder -> reinicio ordenado en {CUENTA_ATRAS} s")
    if args.simular:
        anotar("rescate: [SIMULADO] no se programa el reinicio")
        return 1

    avisar("[REINICIO] Hermes (Linux): la GPU no se recupera. Reinicio ordenado en "
           f"{CUENTA_ATRAS} s ({ahora_txt}). El equipo volvera solo; si tras 10 minutos sigue "
           "en negro, mira /var/log/hermes-rescate-gpu.log.")

    copiar_al_canal()

    # Red de seguridad: si el apagado ordenado se atasca, a los 120 s se fuerza.
    ejecutar(["systemd-run", "--on-active=120", "--unit=hermes-rebote-forzado",
              "systemctl", "reboot", "-f"], 15)
    ok, sal = ejecutar(["systemctl", "reboot"], 20)
    anotar(f"rescate: reboot ordenado ok={ok} {sal}")
    estado.update(primer_fallo="", fallos=0, reinicios=estado["reinicios"] + 1,
                  primer_reinicio=primer.strftime("%Y-%m-%d %H:%M:%S"),
                  ultima_accion="reinicio programado", ultima_hora=ahora_txt)
    guardar_estado(estado)
    copiar_al_canal()
    return 0


if __name__ == "__main__":
    sys.exit(main())
