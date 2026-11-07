#!/usr/bin/env python3
"""
alternar-modelos.py — Mantiene como primario de Hermes deepseek-v4.1-flash,
con mimo-v2.6-flash de relevos si deepseek no va.

Idea: deepseek se satura de vez en cuando (429 "server overloaded") y Hermes
entonces reintenta y salta al respaldo. En vez de quedarse clavado en el malo,
cada pasada se sondean los dos y se deja como primario al que de los dos
responda, con prioridad fija para deepseek.

Reglas (preferencia fija, sin oscilar):
  - Un modelo se considera "viable" si responde al menos 2 de 3 intentos.
  - Manda el PRIMERO de la lista de contendientes que sea viable:
    primero deepseek-v4.1-flash, y solo si no va, mimo-v2.6-flash.
  - Si el primario actual ya es el preferido y responde bien, no se toca.
  - Si ninguno es viable, se deja el primario como esta y se avisa.

Uso:
  alternar-modelos.py              # sondea y cambia si procede
  alternar-modelos.py --probar     # solo sondea, no cambia nada
  alternar-modelos.py -n 5         # intentos por modelo (por defecto 3)
"""

import json
import os
import shutil
import statistics
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid

BASE = "https://opencode.ai/zen/go/v1"
UA = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/126.0 Safari/537.36"
)
ENV = os.path.expanduser("~/.hermes/.env")
LOG = os.path.expanduser("~/.hermes/logs/alternar-modelos.log")
HERMES = os.path.expanduser("~/.hermes/hermes-agent/.hermes/bin/hermes")

# Los dos contendientes, en ORDEN DE PREFERENCIA: el primero que responda
# bien es el que manda. deepseek va primero a peticion de Antonio
# ("deepseek primario, si no mimo"), mimo es el relevos.
CANDIDATOS = ["deepseek-v4.1-flash", "mimo-v2.6-flash"]

MIN_EXITOS = 2          # de 3 intentos, para considerar viable


def log(mensaje):
    linea = f"{time.strftime('%d/%m/%Y %H:%M:%S')} {mensaje}"
    try:
        os.makedirs(os.path.dirname(LOG), exist_ok=True)
        with open(LOG, "a") as f:
            f.write(linea + "\n")
    except Exception:
        pass
    print(linea)


def leer_api_key():
    with open(ENV) as f:
        for linea in f:
            linea = linea.strip()
            if linea.startswith("OPENCODE_GO_API_KEY="):
                valor = linea.split("=", 1)[1].strip().strip('"').strip("'")
                if valor:
                    return valor
    raise SystemExit("No se ha encontrado OPENCODE_GO_API_KEY en ~/.hermes/.env")


def llamar(key, modelo):
    """Devuelve (exito: bool, latencia_ms o None)."""
    sesion = str(uuid.uuid4())
    payload = {
        "model": modelo,
        "messages": [{"role": "user", "content": "responde solo: OK"}],
        "max_tokens": 20,
        "stream": False,
    }
    cab = {
        "Authorization": f"Bearer {key}",
        "User-Agent": UA,
        "Content-Type": "application/json",
        "x-opencode-session": sesion,
    }
    req = urllib.request.Request(
        BASE + "/chat/completions",
        data=json.dumps(payload).encode(),
        headers=cab,
    )
    t0 = time.time()
    try:
        r = urllib.request.urlopen(req, timeout=60)
        r.read()
        return True, (time.time() - t0) * 1000
    except urllib.error.HTTPError:
        return False, None
    except Exception:
        return False, None


def sondear(key, modelo, intentos):
    exitos, latencias = 0, []
    for _ in range(intentos):
        ok, ms = llamar(key, modelo)
        if ok:
            exitos += 1
            latencias.append(ms)
        time.sleep(0.4)
    mediana = statistics.median(latencias) if latencias else None
    return exitos, mediana


def primario_actual():
    """Lee model.default / model.provider con el propio CLI de Hermes."""
    try:
        out = subprocess.run(
            [HERMES, "config", "get", "model"],
            capture_output=True, text=True, timeout=60,
        ).stdout
    except Exception:
        return None, None
    default = provider = None
    for linea in out.splitlines():
        if linea.startswith("default:"):
            default = linea.split(":", 1)[1].strip()
        elif linea.startswith("provider:"):
            provider = linea.split(":", 1)[1].strip()
    return default, provider


def cambiar(new_default, provider):
    if not shutil.which(HERMES) and not os.path.exists(HERMES):
        log(f"  ! no encuentro el binario de Hermes ({HERMES}); no cambio nada")
        return False
    for clave, valor in (("model.default", new_default),
                         ("model.provider", provider)):
        r = subprocess.run(
            [HERMES, "config", "set", clave, valor],
            capture_output=True, text=True, timeout=60,
        )
        if r.returncode != 0:
            log(f"  ! hermes config set {clave} fallo: "
                f"{(r.stderr or r.stdout).strip()[:160]}")
            return False
    return True


def main():
    args = sys.argv[1:]
    probar = "--probar" in args
    intentos = 3
    if "-n" in args:
        intentos = int(args[args.index("-n") + 1])

    key = leer_api_key()
    actual, provider = primario_actual()
    if provider is None:
        provider = "opencode-go"
    log(f"Primario actual: {actual} (provider {provider}) — "
        f"sondeando {intentos} intentos por modelo")

    resultados = {}
    for m in CANDIDATOS:
        exitos, mediana = sondear(key, m, intentos)
        lat = "sin datos" if mediana is None else f"{mediana:.0f} ms"
        resultados[m] = (exitos, mediana)
        log(f"  {m:24s} exitos {exitos}/{intentos}  latencia {lat}")

    viables = {
        m: (e, ms) for m, (e, ms) in resultados.items()
        if e >= MIN_EXITOS and ms is not None
    }

    # Preferencia fija: el primero de CANDIDATOS que responda bien manda.
    # deepseek primero; solo si no va se pasa a mimo.
    mejor = next((m for m in CANDIDATOS if m in viables), None)

    if mejor is None:
        log("  Ningun modelo responde bien ahora; se deja el primario como esta.")
        return 1

    if mejor == actual:
        log(f"  El preferido ({mejor}) responde bien; sin cambio.")
        return 0

    if probar:
        log(f"  [probar] cambiaria a {mejor}")
        return 0

    log(f"  Cambiando primario {actual} -> {mejor}")
    if cambiar(mejor, "opencode-go"):
        nuevo, _ = primario_actual()
        log(f"  Verificado: primario ahora es {nuevo}")
        return 0
    return 1


if __name__ == "__main__":
    sys.exit(main())
