#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
check-documentacion.py — Comprueba que los manuales reflejen la configuración real.

Deriva los datos de los propios JSON activos (nunca de valores fijos) y exige que
aparezcan en `README.md` y en los manuales correspondientes:

  · modelo raíz (`model`)                     → README + 04
  · modelo de cada agente (`agents.*.model`)  → 04
  · tamaño del whitelist NVIDIA               → AGENTS.md + 04
  · cada modelo del whitelist NVIDIA          → AGENTS.md + 04
  · bloque JSON literal del perfil base (04) == opencode.json real
    (whitelist, modelos NVIDIA, compactación, tool_output, modelo raíz y agentes)
  · nº de servidores MCP                      → README
  · nº de servidores LSP (V2 = 0)             → AGENTS.md + 04
  · versión real del CLI (`opencode --version`) → README + 12
  · dependencias npm (`package.json`)         → 04
  · versión real de Strata                    → README + 11
  · kernel real (`uname -r`)                  → hardware-info.md + índice
  · contexto de los modelos locales           → 04 (y Strata en README)
  · estado real de timers/unidades systemd de usuario y su cita en AGENTS.md
  · frases obsoletas (motores automáticos, backup antiguo…) → README + manuales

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
import shutil
import subprocess
import sys
from datetime import datetime

CFG = os.path.expanduser("~/.config/opencode")
DOCS = os.path.join(CFG, "documentacion")
LOG = os.path.join(CFG, "data", "documentacion-check.log")
AGENTS = os.path.join(CFG, "AGENTS.md")
README = os.path.join(DOCS, "README.md")
MAN04 = os.path.join(DOCS, "04-perfiles-opencode-json.md")
MAN05 = os.path.join(DOCS, "05-configuracion-adicional.md")
MAN11 = os.path.join(DOCS, "11-qwen-flash-next-local.md")
MAN12 = os.path.join(DOCS, "12-historial-migracion-v2.md")
MAN13 = os.path.join(DOCS, "13-acceso-movil-servicios.md")
MAN15 = os.path.join(DOCS, "15-backup-completo-y-verificacion-manuales.md")
HWINFO = os.path.join(DOCS, "hardware-info.md")
HWIDX = os.path.join(CFG, "data", "hardware", "index.json")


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


def version_strata():
    """Versión instalada de Strata (`strata --version` → «strata 0.2.15 …»)."""
    try:
        out = subprocess.run(
            ["strata", "--version"], capture_output=True, text=True, timeout=30
        ).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    m = re.search(r"strata\s+(\d+\.\d+\.\d+)", out)
    return m.group(1) if m else None


def kernel_real():
    try:
        return subprocess.run(
            ["uname", "-r"], capture_output=True, text=True, timeout=10
        ).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return None


def numero_en(n, texto):
    """Acepta 131072, 131 072 y 131 072 con espacio fino (como se escribe en los manuales)."""
    if n is None:
        return False
    variantes = {str(n), f"{n:,}", f"{n:,}".replace(",", " "),
                 f"{n:,}".replace(",", "\u202f"), f"{n:,}".replace(",", "\u00a0")}
    return any(v in texto for v in variantes)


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
    txt_11 = leer(MAN11)
    txt_12 = leer(MAN12)
    txt_13 = leer(MAN13)
    txt_15 = leer(MAN15)
    txt_hw = leer(HWINFO)
    txt_agents = leer(AGENTS)
    idx_hw = leer_json(HWIDX)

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
        for modelo in whitelist:
            exigir(modelo in txt_agents, f"modelo NVIDIA {modelo} en AGENTS.md",
                   f"AGENTS.md no menciona el modelo NVIDIA {modelo}")
            exigir(modelo in txt_04, f"modelo NVIDIA {modelo} en 04",
                   f"el manual 04 no menciona el modelo NVIDIA {modelo}")

    # Bloque JSON literal del perfil base en el manual 04: comparar el bloque entero
    # (whitelist, claves de models, compactación, tool_output, modelo raíz y agentes)
    bloque_cfg = None
    for b in re.findall(r"```json\n(.*?)```", txt_04, re.S):
        try:
            d = json.loads(b)
        except (ValueError, TypeError):
            continue
        if isinstance(d, dict) and "providers" in d:
            bloque_cfg = d
            break
    if bloque_cfg is None:
        desfases.append("el manual 04 no contiene un bloque ```json con la configuración base")
    else:
        real_nv = (base.get("providers") or {}).get("nvidia") or {}
        man_nv = (bloque_cfg.get("providers") or {}).get("nvidia") or {}
        exigir(man_nv.get("whitelist") == real_nv.get("whitelist"),
               "bloque JSON del 04: whitelist NVIDIA idéntica al perfil",
               "el bloque JSON del manual 04 no coincide con providers.nvidia.whitelist real")
        real_nv_models = sorted((real_nv.get("models") or {}).keys())
        man_nv_models = sorted((man_nv.get("models") or {}).keys())
        exigir(man_nv_models == real_nv_models,
               "bloque JSON del 04: modelos NVIDIA idénticos al perfil",
               f"el bloque JSON del manual 04 lista {man_nv_models} y el perfil real {real_nv_models}")
        exigir(bloque_cfg.get("model") == base.get("model"),
               f"bloque JSON del 04: modelo raíz {base.get('model')}",
               f"el bloque JSON del manual 04 no coincide con el modelo raíz real ({base.get('model')})")
        for clave in ("compaction", "tool_output"):
            exigir(bloque_cfg.get(clave) == base.get(clave),
                   f"bloque JSON del 04: {clave} coincide con el perfil",
                   f"el bloque JSON del manual 04 no coincide con {clave} real ({base.get(clave)})")
        real_agents = {k: (v or {}).get("model") for k, v in (base.get("agents") or {}).items()
                       if isinstance(v, dict) and (v or {}).get("model")}
        man_agents = {k: (v or {}).get("model") for k, v in (bloque_cfg.get("agents") or {}).items()
                      if isinstance(v, dict) and (v or {}).get("model")}
        for nombre, modelo in sorted(real_agents.items()):
            exigir(man_agents.get(nombre) == modelo,
                   f"bloque JSON del 04: agente {nombre} → {modelo}",
                   f"el bloque JSON del manual 04 no coincide en el agente {nombre} ({man_agents.get(nombre)})")
        # compactación y tool_output también en texto legible del 04
        comp = base.get("compaction") or {}
        buf = (comp.get("buffer") if isinstance(comp, dict) else None)
        if isinstance(buf, int):
            exigir(numero_en(buf, txt_04), f"compactación buffer {buf} en 04",
                   f"el manual 04 no refleja compaction.buffer = {buf}")
        to = base.get("tool_output") or {}
        if isinstance(to, dict):
            for clave_txt, valor in (("max_lines", to.get("max_lines")), ("max_bytes", to.get("max_bytes"))):
                if isinstance(valor, int):
                    exigir(numero_en(valor, txt_04), f"tool_output.{clave_txt} {valor} en 04",
                           f"el manual 04 no refleja tool_output.{clave_txt} = {valor}")

    # Estado real de timers y unidades systemd de usuario (y su cita en AGENTS.md)
    unidades = [
        ("opencode-sync.timer", "enabled"),
        ("check-nvidia-whitelist.timer", "enabled"),
        ("check-mega-pr.timer", "enabled"),
        ("lm-studio-watchdog.timer", "disabled"),
        ("sync-obsidian.path", "enabled"),
    ]
    if shutil.which("systemctl"):
        for unidad, esperado in unidades:
            exigir(unidad in txt_agents, f"AGENTS.md cita {unidad}",
                   f"AGENTS.md no cita la unidad {unidad}")
            try:
                r = subprocess.run(["systemctl", "--user", "is-enabled", unidad],
                                   capture_output=True, text=True, timeout=10)
                estado = (r.stdout or "").strip()
            except (OSError, subprocess.SubprocessError):
                avisos.append(f"no se pudo consultar el estado de {unidad}")
                continue
            exigir(estado == esperado, f"{unidad}: {esperado}",
                   f"{unidad} está «{estado or 'desconocido'}» y se espera «{esperado}»")
    else:
        avisos.append("systemctl no disponible: no se consultó el estado de timers")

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

    # Versión real de Strata
    v_strata = version_strata()
    if v_strata:
        exigir(v_strata in txt_readme, f"versión de Strata en README ({v_strata})",
               f"el README no menciona la versión de Strata {v_strata}")
        exigir(v_strata in txt_11, f"versión de Strata en 11 ({v_strata})",
               f"el manual 11 no menciona la versión de Strata {v_strata}")
    else:
        avisos.append("no se pudo obtener la versión de Strata (strata --version)")

    # Kernel real → manual de hardware e índice
    kern = kernel_real()
    if kern:
        exigir(kern in txt_hw, f"kernel real en hardware-info.md ({kern})",
               f"hardware-info.md no refleja el kernel real {kern}")
        k_idx = (idx_hw.get("os") or {}).get("kernel")
        exigir(k_idx == kern, f"kernel real en el índice de hardware ({kern})",
               f"data/hardware/index.json dice «{k_idx or 'nada'}» y el kernel real es {kern}")
    else:
        avisos.append("no se pudo obtener el kernel real (uname -r)")

    # Contexto de los modelos locales → 04 (y Strata también en README)
    providers = base.get("providers", {}) or {}
    for nombre in ("strata", "flashnext", "local"):
        conf = providers.get(nombre) or {}
        for mid, mm in (conf.get("models") or {}).items():
            ctx = ((mm or {}).get("limit") or {}).get("context")
            if not ctx:
                continue
            exigir(numero_en(ctx, txt_04),
                   f"contexto {nombre}/{mid} ({ctx}) en 04",
                   f"el manual 04 no refleja el contexto {ctx} de {nombre}/{mid}")
            if nombre == "strata":
                exigir(numero_en(ctx, txt_readme),
                       f"contexto de Strata ({ctx}) en README",
                       f"el README no refleja el contexto real de Strata ({ctx})")

    # Frases obsoletas que ya han provocado desfases reales
    prohibidos = [
        ("auto-arrancado", "dice que un motor se arranca solo (política 16/11/2026)"),
        ("Lo arranca `ocv`/`opencode`", "atribuye el arranque de Strata a `ocv`/`opencode`"),
        ("(64K, visión)", "contexto antiguo de Strata (ahora 131 072)"),
        ("bash ~/Config/opencode/backup-opencode.sh", "backup manual antiguo (ahora backup-completo.sh)"),
    ]
    for pat, motivo in prohibidos:
        for nombre, texto in (("README", txt_readme), ("04", txt_04), ("05", leer(MAN05)),
                              ("11", txt_11), ("13", txt_13)):
            if pat in texto:
                desfases.append(f"el manual {nombre} {motivo}: «{pat}»")

    # El backup manual recomendado debe ser el orquestador
    exigir("backup-completo.sh" in txt_readme,
           "el README recomienda backup-completo.sh",
           "el README no recomienda backup-completo.sh")
    exigir("Refresco de datos dinámicos" in txt_15,
           "el manual 15 documenta el refresco de datos dinámicos",
           "el manual 15 no documenta el paso 0 (refresco de datos dinámicos)")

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
