#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
check-documentacion.py — Comprueba que los manuales reflejen la configuración real.

Deriva los datos de los propios JSON activos (nunca de valores fijos) y exige que
aparezcan en `README.md` y en los manuales correspondientes:

  · modelo raíz (`model`)                     → README + 04
  · modelo de cada agente (`agents.*.model`)  → 04
  · tamaño del whitelist NVIDIA               → AGENTS.md + 04
  · nº de servidores MCP                      → README
  · nº de servidores LSP (V2 = 0)             → AGENTS.md + 04
  · versión real del CLI (`opencode --version`) → README + 12
  · dependencias npm (`package.json`)         → 04

Además valida la plantilla obligatoria de los manuales numerados y del README:
H1 en la primera línea, tabla `| ⚙️ Estado | 📅 Fecha | 👤 Usuario |` e índice.

Uso:
  python3 check-documentacion.py              # avisa (siempre rc 0)
  python3 check-documentacion.py --estricto   # aborta (rc 1) si hay desfases
  python3 check-documentacion.py --sin-docs   # no comprueba nada (rc 0)

Log: ~/.config/opencode/data/documentacion-check.log
"""

import argparse
import glob
import json
import os
import re
import subprocess
import sys
from datetime import datetime

CFG = os.path.expanduser("~/.config/opencode")
DOCS = os.path.join(CFG, "documentacion")
LOG = os.path.join(CFG, "data", "documentacion-check.log")
AGENTS = os.path.join(CFG, "AGENTS.md")
README = os.path.join(DOCS, "README.md")
MAN04 = os.path.join(DOCS, "04-perfiles-opencode-json.md")
MAN12 = os.path.join(DOCS, "12-historial-migracion-v2.md")


def leer(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read()
    except OSError:
        return ""


def leer_json(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return {}


def version_cli():
    """Versión real del CLI (sin ANSI). El lanzador ~/.local/bin/opencode puede
    imprimir avisos, así que se prefiere el binario real /usr/bin/opencode."""
    for cmd in ("/usr/bin/opencode", "opencode"):
        try:
            out = subprocess.run(
                [cmd, "--version"], capture_output=True, text=True, timeout=30
            ).stdout
        except (OSError, subprocess.SubprocessError):
            continue
        out = re.sub(r"\x1b\[[0-9;]*m", "", out)
        m = re.search(r"(\d+\.\d+\.\d+)", out)
        if m:
            return m.group(1)
    return None


def main():
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("--estricto", action="store_true", help="aborta (rc 1) si hay desfases")
    ap.add_argument("--sin-docs", action="store_true", help="no comprueba la documentación")
    args = ap.parse_args()

    if args.sin_docs:
        print("⏭️  Verificación de documentación omitida (--sin-docs)")
        return 0

    base = leer_json(os.path.join(CFG, "opencode.json"))
    cli = leer_json(os.path.join(CFG, "cli.json"))
    pkg = leer_json(os.path.join(CFG, "package.json"))

    agents = base.get("agents", {}) or {}
    whitelist = ((base.get("providers") or {}).get("nvidia") or {}).get("whitelist", []) or []
    mcp = ((base.get("mcp") or {}).get("servers") or {})
    lsp = base.get("lsp") or {}

    txt_readme = leer(README)
    txt_04 = leer(MAN04)
    txt_12 = leer(MAN12)
    txt_agents = leer(AGENTS)

    ok, desfases, avisos = [], [], []

    def exigir(cond, bien, mal):
        if cond:
            ok.append(bien)
        else:
            desfases.append(mal)

    # ─── Datos derivados ───
    raiz = base.get("model")
    exigir(bool(raiz), f"modelo raíz: {raiz}", "modelo raíz ausente en opencode.json")
    if raiz:
        exigir(raiz in txt_readme, f"modelo raíz en README ({raiz})", f"el README no menciona el modelo raíz {raiz}")
        exigir(raiz in txt_04, f"modelo raíz en 04 ({raiz})", f"el manual 04 no menciona el modelo raíz {raiz}")

    # Agentes (se omite `title`: es un agente oculto que no se documenta por modelo)
    for nombre, conf in sorted(agents.items()):
        if not isinstance(conf, dict) or nombre == "title":
            continue
        modelo = conf.get("model")
        if not modelo:
            continue
        exigir(modelo in txt_04, f"agente {nombre}: {modelo}", f"el manual 04 no menciona el modelo de {nombre} ({modelo})")

    # Whitelist NVIDIA
    n_wl = len(whitelist)
    if n_wl:
        exigir(f"{n_wl} modelos" in txt_agents, f"whitelist NVIDIA: {n_wl} modelos en AGENTS.md",
               f"AGENTS.md no dice «{n_wl} modelos» en el whitelist NVIDIA")
        exigir(f"{n_wl} modelos" in txt_04, f"whitelist NVIDIA: {n_wl} modelos en 04",
               f"el manual 04 no dice «{n_wl} modelos» en el whitelist NVIDIA")

    # MCP
    n_mcp = len(mcp)
    exigir(f"{n_mcp} MCP" in txt_readme, f"{n_mcp} servidores MCP en README",
           f"el README no dice «{n_mcp} MCP»")

    # LSP (V2 no los ejecuta)
    n_lsp = len(lsp)
    if n_lsp == 0:
        patron = re.compile(r"V2\s+no\s+(ejecuta|los ejecuta)", re.IGNORECASE)
        exigir("no ejecuta" in txt_agents or "no los ejecuta" in txt_agents,
               "AGENTS.md aclara que V2 no ejecuta LSP",
               "AGENTS.md no aclara que V2 no ejecuta LSP")
        exigir(bool(patron.search(txt_04)), "el manual 04 aclara que V2 no ejecuta LSP",
               "el manual 04 no aclara que V2 no ejecuta LSP")
    else:
        exigir(f"{n_lsp} servidores LSP" in txt_04, f"{n_lsp} servidores LSP en 04",
               f"el manual 04 no dice «{n_lsp} servidores LSP»")

    # Versión del CLI
    ver = version_cli()
    if ver:
        exigir(ver in txt_readme, f"versión del CLI en README ({ver})",
               f"el README no menciona la versión del CLI {ver}")
        exigir(ver in txt_12, f"versión del CLI en 12 ({ver})",
               f"el manual 12 no menciona la versión del CLI {ver}")
    else:
        avisos.append("no se pudo obtener la versión del CLI (opencode --version)")

    # Dependencias npm
    if pkg == {}:
        exigir("package.json" in txt_04 and "vacío" in txt_04,
               "dependencias npm (package.json vacío) documentadas en 04",
               "el manual 04 no documenta que package.json está vacío")

    # ─── Formato obligatorio de los manuales ───
    objetivos = sorted(glob.glob(os.path.join(DOCS, "[0-9][0-9]-*.md"))) + [README]
    for path in objetivos:
        txt = leer(path)
        nombre = os.path.basename(path)
        lineas = txt.splitlines()
        fallos = []
        if not (lineas and re.match(r"^# \S", lineas[0])):
            fallos.append("sin H1 en la primera línea")
        if "| ⚙️ Estado | 📅 Fecha | 👤 Usuario |" not in txt:
            fallos.append("sin tabla de estado")
        if "## 📑 Índice" not in txt:
            fallos.append("sin índice")
        if fallos:
            desfases.append(f"formato de {nombre}: " + ", ".join(fallos))
        else:
            ok.append(f"formato de {nombre}")

    # cli.json: si existe, se informa del tema y plugins (sin exigencia documental)
    if cli.get("plugins"):
        ok.append(f"cli.json: {len(cli['plugins'])} plugin(s) declarados")

    # ─── Salida ───
    cabecera = f"════ Verificación de documentación — {datetime.now().strftime('%d/%m/%Y %H:%M')} ════"
    lineas = [cabecera]
    lineas += [f"✅ {m}" for m in ok if os.environ.get("CHECK_DOC_VERBOSE") == "1"]
    lineas += [f"❌ DESFASE: {m}" for m in desfases]
    lineas += [f"⚠️  AVISO: {m}" for m in avisos]
    lineas.append(f"Resultado: {len(desfases)} desfase(s) · {len(avisos)} aviso(s) · {len(ok)} comprobación(es) OK")
    if desfases:
        lineas.append("Corrige los desfases en ~/.config/opencode/documentacion/ y vuelve a pasar el check.")
    else:
        lineas.append("✅ Los manuales reflejan la configuración real.")

    texto = "\n".join(lineas)
    print(texto)
    try:
        os.makedirs(os.path.dirname(LOG), exist_ok=True)
        with open(LOG, "a", encoding="utf-8") as fh:
            fh.write(texto + "\n\n")
    except OSError:
        pass

    if desfases and args.estricto:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
