#!/usr/bin/env python3
"""Seguimiento del estado de entrega de los mensajes RCS a María (solo lectura) — Windows.

Adaptación de ~/.hermes/scripts/registro-entrega-rcs.py (Linux) al perfil de Windows.
Lee el hilo de María en Google Messages por CDP, compara el estado de cada mensaje
(Enviado / Entregado / Leído) con el guardado y anota los cambios. Si un mensaje pasa a
«Leído», lo imprime para que el cron lo avise por Telegram.

No envía nada. No abre la conversación de Alicia. Cierra el navegador si lo abrió él.
No toca el registro legal: ese vive en Linux (`~/documentacion legal/…`) y lo regenera
`gen-registro.py` allí. Aquí solo se guarda el estado local y se avisa.

Uso:
    registro-entrega-rcs.py            # comprueba y anota
    registro-entrega-rcs.py --verbose  # imprime también los cambios menores
"""
import glob
import json
import os
import re
import subprocess
import sys
import time
import unicodedata
import urllib.request

MARCADOR = ".hermes-sync"
PUERTO = 9224
NOMBRE = "María Martinez Castillo"
ID_CONOCIDO = "CgiwiivKI7_c_RICNDg"
VERBOSE = "--verbose" in sys.argv

PERFIL = os.path.join(os.environ.get("LOCALAPPDATA") or os.path.expanduser("~"), "hermes")
BASE = os.path.join(PERFIL, "registro-comunicaciones")
ESTADO = os.path.join(BASE, "entrega-rcs.json")
LOG = os.path.join(BASE, "entrega-rcs.log")

CREATE_NO_WINDOW = 0x08000000


# ------------------------------------------------------- intérprete con websocket
def tiene_websocket(exe):
    try:
        r = subprocess.run([exe, "-c", "import websocket"], capture_output=True, timeout=60)
        return r.returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def relanzar_si_falta_websocket():
    """El python del cron (venv de Hermes) no trae websocket-client: nos relanzamos."""
    try:
        import websocket  # noqa: F401
        return
    except ModuleNotFoundError:
        pass
    if os.environ.get("_RCS_RELANZADO"):
        raise SystemExit("Sin websocket-client en ningún intérprete disponible")
    candidatos = ["C:/Python314/python.exe"]
    candidatos += sorted(glob.glob(os.path.join(PERFIL, "tools", "python-*", "python.exe")),
                         reverse=True)
    for exe in candidatos:
        if exe == sys.executable or not os.path.exists(exe) or not tiene_websocket(exe):
            continue
        env = dict(os.environ, _RCS_RELANZADO="1")
        rc = subprocess.call([exe, os.path.abspath(__file__)] + sys.argv[1:], env=env)
        raise SystemExit(rc)
    raise SystemExit("Sin websocket-client en ningún intérprete disponible")


relanzar_si_falta_websocket()
import websocket  # noqa: E402  (ya garantizado)


# ------------------------------------------------------------------ navegador
def carpeta_compartida():
    candidatos = ["D:/HermesSync", os.path.expanduser("~/HermesSync")]
    candidatos += [f"{L}:/HermesSync" for L in "EFGHIJKLMNOPQRSTUVWXYZ"]
    for base in candidatos:
        try:
            if os.path.exists(os.path.join(base, MARCADOR)):
                return base
        except OSError:
            continue
    return None


def lanzador():
    for carpeta in (os.path.join(carpeta_compartida() or "", "windows", "messages"),
                    os.path.join(PERFIL, "dual-boot", "messages")):
        for nombre in ("messages-hermes.ps1", "messages-hermes.cmd"):
            ruta = os.path.join(carpeta, nombre)
            if os.path.exists(ruta):
                return ruta
    return None


def hay_navegador():
    try:
        urllib.request.urlopen(f"http://127.0.0.1:{PUERTO}/json/version", timeout=2)
        return True
    except Exception:
        return False


def abrir_navegador():
    ruta = lanzador()
    if not ruta:
        print("⚠️ Seguimiento RCS: no encuentro el lanzador de Mensajes en Windows")
        return False
    if ruta.endswith(".ps1"):
        orden = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", ruta]
    else:
        orden = ["cmd", "/c", ruta]
    subprocess.Popen(orden, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     creationflags=CREATE_NO_WINDOW)
    for _ in range(40):
        if hay_navegador():
            return True
        time.sleep(1)
    return False


def cerrar_navegador():
    """Browser.close por CDP y, si no basta, matar SOLO el chrome de este perfil."""
    try:
        v = json.load(urllib.request.urlopen(f"http://127.0.0.1:{PUERTO}/json/version", timeout=5))
        ws = websocket.create_connection(v["webSocketDebuggerUrl"], suppress_origin=True,
                                         timeout=10)
        ws.send(json.dumps({"id": 1, "method": "Browser.close"}))
        time.sleep(1)
        try:
            ws.close()
        except Exception:
            pass
    except Exception:
        pass
    time.sleep(2)
    if hay_navegador():
        ps = ("Get-CimInstance Win32_Process -Filter \"Name='chrome.exe'\" | "
              "Where-Object { $_.CommandLine -like '*messages-perfil-win*' } | "
              "ForEach-Object { Stop-Process -Id $_.ProcessId -Force }")
        subprocess.run(["powershell", "-NoProfile", "-Command", ps],
                       capture_output=True, creationflags=CREATE_NO_WINDOW)


# ---------------------------------------------------------------- CDP
class Sesion:
    def __init__(self):
        tabs = json.load(urllib.request.urlopen(f"http://127.0.0.1:{PUERTO}/json", timeout=10))
        self.tab = [t for t in tabs if t.get("type") == "page"
                    and "messages.google.com" in t.get("url", "")][0]
        self.ws = websocket.create_connection(self.tab["webSocketDebuggerUrl"],
                                              suppress_origin=True, timeout=40)
        self._n = 0

    def cmd(self, m, **p):
        self._n += 1
        self.ws.send(json.dumps({"id": self._n, "method": m, "params": p}))
        while True:
            r = json.loads(self.ws.recv())
            if r.get("id") == self._n:
                return r.get("result", {})

    def js(self, e):
        return self.cmd("Runtime.evaluate", expression=e, returnByValue=True,
                        awaitPromise=True).get("result", {}).get("value")

    def cerrar(self):
        try:
            self.ws.close()
        except Exception:
            pass


def abrir_hilo(s):
    """Navega a la conversación de María; devuelve True si está abierta.

    En Windows la lista tarda en poblarse y el nombre lleva tilde, así que:
    se espera a que haya items, se compara sin acentos y se navega por href.
    """
    def norm(t):
        t = (t or "").lower()
        return "".join(c for c in unicodedata.normalize("NFD", t)
                       if unicodedata.category(c) != "Mn")

    objetivo = norm(NOMBRE)
    destino = None
    for _ in range(30):                       # hasta ~30 s a que cargue la lista
        n = s.js("document.querySelectorAll('mws-conversation-list-item').length") or 0
        if n:
            s.js("(()=>{const l=[...document.querySelectorAll('mws-conversation-list,[role=list],"
                 "mws-conversations-list *')].filter(e=>e.scrollHeight>e.clientHeight+50);"
                 "l.forEach(e=>e.scrollTop=e.scrollHeight);})()")
            filas = s.js("""JSON.stringify([...document.querySelectorAll('mws-conversation-list-item')]
                .map(function(e){var a=e.querySelector('a.list-item');
                                 var nm=e.querySelector('[data-e2e-conversation-name]');
                                 return [(nm?nm.innerText:'').trim(),
                                         a?a.getAttribute('href'):null];}))""")
            for nombre, href in (json.loads(filas) if filas else []):
                if href and objetivo in norm(nombre):
                    destino = href
                    break
            if destino:
                break
        time.sleep(1)

    s.js(f"location.href={json.dumps(destino or '/web/conversations/' + ID_CONOCIDO)}")
    for _ in range(15):                       # hasta ~30 s a que pinte el hilo
        time.sleep(2)
        if (s.js("document.querySelectorAll('mws-message-wrapper').length") or 0) > 0:
            return True
    return False


def leer_estados(s):
    """Devuelve [{saliente, label, texto}] del hilo abierto."""
    prev = -1
    for _ in range(25):
        n = s.js("document.querySelectorAll('mws-message-wrapper').length") or 0
        if n == prev:
            break
        prev = n
        s.js("(()=>{const c=[...document.querySelectorAll('mws-messages-list *,[role=main] *')]"
             ".filter(e=>e.scrollHeight>e.clientHeight+100)"
             ".sort((a,b)=>b.scrollHeight-a.scrollHeight);if(c.length)c[0].scrollTop=0;})()")
        time.sleep(0.7)
    raw = s.js("""
    (() => {
      const out=[];
      for(const w of document.querySelectorAll('mws-message-wrapper')){
        const etiquetas=[...w.querySelectorAll('[aria-label]')]
            .map(e=>e.getAttribute('aria-label')||'')
            .filter(t=>/Enviado el|Entregado|Leído|Enviando|Fallido|No entregado|Pendiente/.test(t));
        out.push({out: w.getAttribute('is-outgoing')==='true',
                  label: etiquetas[0] || ((w.querySelector('[aria-label]')||{}).getAttribute
                          ? (w.querySelector('[aria-label]')||{}).getAttribute('aria-label')||'' : ''),
                  txt: ((w.querySelector('[data-e2e-text-message-content]')||{}).innerText||'').trim()});
      }
      return JSON.stringify(out);
    })()""")
    return json.loads(raw)


MESES = {"enero": 1, "febrero": 2, "marzo": 3, "abril": 4, "mayo": 5, "junio": 6, "julio": 7,
         "agosto": 8, "septiembre": 9, "octubre": 10, "noviembre": 11, "diciembre": 12}
ESTADOS = ("Leído", "Entregado", "Enviado", "Enviando", "Fallido", "No entregado")


def normaliza(m):
    est = next((k for k in ESTADOS if k in m["label"]), "—")
    mm = re.search(r"el (\d{1,2}) de (\w+) de (\d{4}) a las (\d{1,2}:\d{2})", m["label"])
    if mm and mm.group(2).lower() in MESES:
        d, mes, a, h = (int(mm.group(1)), MESES[mm.group(2).lower()], mm.group(3), mm.group(4))
        fecha, hora = f"{d:02d}/{mes:02d}/{a}", h
    else:
        fecha, hora = "??", "??"
    return {"fecha": fecha, "hora": hora, "estado": est,
            "saliente": bool(m["out"]), "texto": re.sub(r"\s+", " ", m["txt"])[:120]}


def main():
    os.makedirs(BASE, exist_ok=True)
    propio = False
    if not hay_navegador():
        if not abrir_navegador():
            print("⚠️ Seguimiento RCS: no se pudo abrir el navegador de Mensajes")
            return 1
        propio = True
    try:
        s = Sesion()
        if not abrir_hilo(s):
            print("⚠️ Seguimiento RCS: no se pudo abrir el hilo de María")
            s.cerrar()
            return 1
        crudo = leer_estados(s)
        s.cerrar()
    finally:
        if propio:
            cerrar_navegador()

    ahora = {}
    for m in crudo:
        d = normaliza(m)
        if not d["saliente"]:
            continue
        ahora[f"{d['fecha']} {d['hora']}"] = d

    previo = {}
    if os.path.exists(ESTADO):
        try:
            previo = json.load(open(ESTADO, encoding="utf-8"))
        except Exception:
            previo = {}

    cambios = []
    for k, d in ahora.items():
        antes = previo.get(k, {}).get("estado")
        if antes and antes != d["estado"]:
            cambios.append((k, antes, d["estado"], d["texto"]))
        elif not antes and VERBOSE:
            cambios.append((k, "nuevo", d["estado"], d["texto"]))

    json.dump(ahora, open(ESTADO, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    leidos = sum(1 for d in ahora.values() if d["estado"] == "Leído")
    total = len(ahora)

    with open(LOG, "a", encoding="utf-8") as f:
        f.write(time.strftime("%d/%m/%Y %H:%M") + f" · {leidos}/{total} leídos")
        for k, a, b, t in cambios:
            f.write(f" · {k}: {a} → {b}")
        f.write("\n")

    # el cron solo habla si algo cambió a «Leído»
    avisos = [c for c in cambios if c[2] == "Leído"]
    if avisos:
        lineas = [f"📩 María ha leído {len(avisos)} mensaje{'s' if len(avisos) != 1 else ''}:"]
        for k, a, b, t in avisos:
            lineas.append(f"· {k} — «{t[:60]}…»" if len(t) > 60 else f"· {k} — «{t}»")
        print("\n".join(lineas))
    elif VERBOSE:
        print(f"{leidos}/{total} leídos, sin cambios")
    return 0


if __name__ == "__main__":
    sys.exit(main())
