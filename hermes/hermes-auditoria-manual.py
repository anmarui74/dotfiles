#!/usr/bin/env python3
# hermes-auditoria-manual.py — Contrasta ~/Config/hermes/AGENTS.md con la configuración viva
# de Hermes: inventario del esquema, unidades systemd, alias de modelo, skills propias,
# modelos locales, whitelist NVIDIA, parche del CLI, espejo de Obsidian y copias del manual.
#
# Uso:  hermes-auditoria-manual [--json] [--sin-espejo]
# Salida: 0 = sin desfases · 1 = hay desfases · 2 = error de entorno
#
# Es la comprobación que se ejecuta antes de dar por bueno un cambio del esquema
# (ver ~/Config/hermes/AGENTS.md, sección «Herramientas propias»).
import json
import os
import re
import subprocess
import sys

HOME = os.path.expanduser("~")
BASE = os.environ.get("BACKUP_BASE", f"{HOME}/Config/hermes")
HERMES = os.environ.get("HERMES_HOME", f"{HOME}/.hermes")
VAULT = os.environ.get("HERMES_VAULT_HERMES", f"{HOME}/MEGA/Obsidian/armarui74/Hermes")
MANUAL = f"{BASE}/AGENTS.md"

JSON_OUT = "--json" in sys.argv
SIN_ESPEJO = "--sin-espejo" in sys.argv

if not os.path.isfile(MANUAL):
    print(f"❌ no encuentro el manual: {MANUAL}", file=sys.stderr)
    sys.exit(2)
MAN = open(MANUAL, encoding="utf-8").read()

fallos, avisos, ok = [], [], 0


def check(cond, msg):
    global ok
    if cond:
        ok += 1
    else:
        fallos.append(msg)


def aviso(msg):
    avisos.append(msg)


def sh(cmd):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True).stdout


def citado(nombre):
    """El manual usa formas abreviadas: 'x.{sh,py}', 'hermes-dual-sync-{import,export,...}.service'."""
    if nombre in MAN:
        return True
    for abrev in re.findall(r"[\w./-]*\{[^{}]+\}[\w./-]*", MAN):
        prefijo, resto = abrev.split("{", 1)
        cuerpo, sufijo = resto.split("}", 1)
        if any(prefijo + p.strip() + sufijo == nombre for p in cuerpo.split(",")):
            return True
    return False


# ─── 1. Inventario: árbol del manual vs directorio real ───
IGNORAR = {"AGENTS.md", "sync.log", "__pycache__"}
for f in sorted(os.listdir(BASE)):
    if f in IGNORAR or f.startswith(".") or ".bak-" in f or f.endswith(".log"):
        continue
    check(citado(f) or f.split(".")[0] in MAN, f"fichero del esquema sin documentar: {f}")

# ─── 2. Unidades systemd del esquema ───
for d in ("units", "dual-boot/systemd-user"):
    p = f"{BASE}/{d}"
    if not os.path.isdir(p):
        aviso(f"no existe {d}/ (¿restauración parcial?)")
        continue
    for u in sorted(os.listdir(p)):
        check(citado(u), f"unidad no citada en el manual: {d}/{u}")

if sh("command -v systemctl"):
    # Las unidades transitorias (systemd-run --user, p. ej. la que relanza la app)
    # no son "instaladas": desaparecen al terminar y no se documentan en el manual.
    activas = [l.split()[0] for l in sh("systemctl --user list-unit-files --no-pager --no-legend").splitlines()
               if l.strip() and "transient" not in l]
    for tok in sorted({t for t in activas if re.match(r"^(hermes|lm-studio)", t)
                       and t.endswith((".service", ".timer", ".path"))}):
        check(citado(tok), f"unidad instalada no citada: {tok}")
else:
    aviso("systemctl no disponible: no se comprueban las unidades instaladas")

# ─── 3. Alias de modelo: config.yaml ↔ tabla del manual ↔ export de Windows ───
cfg = f"{HERMES}/config.yaml"
aliases = {}
if os.path.isfile(cfg):
    # Leer el bloque model.aliases por indentación, no con un regex de bloque cerrado:
    # un alias multilínea (p. ej. flashnext/strata) cortaba la captura y los alias
    # posteriores (vision) desaparecían del recuento. Solo cuentan los de valor simple.
    lineas = open(cfg, encoding="utf-8").read().splitlines()
    ini = next((i for i, l in enumerate(lineas) if l == "  aliases:"), None)
    if ini is not None:
        for l in lineas[ini + 1:]:
            if l.strip() and (len(l) - len(l.lstrip())) <= 2:
                break
            m = re.match(r"^    ([a-z0-9_.\-]+):\s*(\S.*)$", l)
            if m:
                aliases[m.group(1)] = m.group(2).strip()
    if not aliases:
        aviso("el bloque  aliases:  de config.yaml no tiene entradas de valor simple")
else:
    aviso("no encuentro config.yaml")
tabla = dict(re.findall(r"^\|\s*`([a-z0-9\-]+)`\s*\|\s*`([^`]+)`", MAN, re.M))
if aliases:
    check(len(aliases) == len(tabla), f"alias: manual {len(tabla)} vs config {len(aliases)}")
    for k, v in aliases.items():
        check(tabla.get(k) == v, f"alias {k}: manual={tabla.get(k)} config={v}")
else:
    aviso("no pude leer model.aliases de config.yaml")

exp_path = f"{BASE}/dual-boot/windows/alias-modelos.json"
if os.path.isfile(exp_path) and aliases:
    try:
        exp = json.load(open(exp_path, encoding="utf-8"))
        check(exp.get("aliases") == aliases, "alias-modelos.json (Windows) != alias vivos")
    except Exception as e:
        aviso(f"alias-modelos.json ilegible: {e}")

# ─── 4. Skills propias ───
sk = f"{HERMES}/skills/autonomous-ai-agents"
if os.path.isdir(sk):
    propias = sorted(d for d in os.listdir(sk)
                     if d.startswith("hermes-") or d == "modelos-locales-dimensionado")
    for s in propias:
        check(citado(s), f"skill propia no citada en el manual: {s}")

# ─── 5. Modelos locales (no viajan en el tarball) ───
models = f"{HOME}/.lmstudio/models"
if os.path.isdir(models):
    conocidos = ("Qwen3.8-9B-Q6_K", "Qwen3.5-9B-Q6_K", "gemma-4-E4B-it")
    for g in sh(f"find {models} -name '*.gguf'").splitlines():
        check(any(c in os.path.basename(g) for c in conocidos),
              f"modelo sin documentar en ~/.lmstudio/models: {os.path.basename(g)}")
    m = re.search(r"`~/\.lmstudio/models/` \(~(\d+) GB\)", MAN)
    real = sh(f"du -sm {models}").split()
    if m and real:
        real_gb = int(real[0]) // 1024
        check(abs(real_gb - int(m.group(1))) <= 2,
              f"modelos: manual ~{m.group(1)} GB vs real {real_gb} GB")
    elif not m:
        aviso("el manual no declara el tamaño de ~/.lmstudio/models")
else:
    aviso("~/.lmstudio/models no existe: no se comprueba el inventario de modelos")

# ─── 6. Whitelist NVIDIA viva ───
oc = f"{HOME}/.config/opencode/opencode.json"
if os.path.isfile(oc) and os.path.isfile(exp_path):
    try:
        def wls(o):
            if isinstance(o, dict):
                for k, v in o.items():
                    if k == "whitelist" and isinstance(v, list):
                        yield v
                    yield from wls(v)
            elif isinstance(o, list):
                for i in o:
                    yield from wls(i)
        vivo = sorted(next(wls(json.load(open(oc, encoding="utf-8")))))
        exp = sorted(json.load(open(exp_path, encoding="utf-8")).get("whitelist_nvidia", []))
        check(vivo == exp, "whitelist NVIDIA de opencode.json != export de Windows")
    except Exception as e:
        aviso(f"whitelist NVIDIA no comprobable: {e}")

# ─── 7. Piezas del esquema: parche, contexto de LM Studio, python313 ───
parche = f"{BASE}/hermes-parche-ctrlq.sh"
if os.path.isfile(parche) and os.path.isdir(f"{HERMES}/hermes-agent/.git"):
    est = subprocess.run(["bash", parche, "estado"], capture_output=True, text=True).returncode
    if est in (0, 1):
        check(est == 0, "parche Ctrl+Q NO aplicado (hermes-parche-ctrlq aplicar)")
    else:
        aviso("parche Ctrl+Q en conflicto (revisa 'hermes-parche-ctrlq estado')")
sha = sh(f"sha256sum {BASE}/parches/ctrl-q-corta-audio.patch 2>/dev/null").split()
if sha:
    check(sha[0].startswith("1309c4cc93"), f"sha256 del parche distinto al documentado: {sha[0][:12]}")

settings = f"{HOME}/.lmstudio/settings.json"
if os.path.isfile(settings):
    try:
        st = json.load(open(settings, encoding="utf-8")).get("defaultContextLength")
        val = st.get("value", 0) if isinstance(st, dict) else st
        check(int(val) >= 65536, f"defaultContextLength insuficiente: {st}")
    except Exception as e:
        aviso(f"settings.json de LM Studio ilegible: {e}")

if sh("command -v pacman"):
    check(sh("pacman -Q python313").startswith("python313"), "python313 no instalado (stack de voz)")

# ─── 8. Espejo de Obsidian (fiel a los orígenes) ───
NOTAS = [(f"{BASE}/AGENTS.md", "💻 Manual de Hermes — AGENTS.md"),
         (f"{BASE}/SISTEMA-CACHYOS.md", "💻 Sistema — Inventario del equipo · SISTEMA-CACHYOS.md"),
         (f"{BASE}/NOTA-FUSION-CONVERSACIONES.md", "💻 Dual boot — Fusión de conversaciones · NOTA-FUSION-CONVERSACIONES.md"),
         (f"{BASE}/sesion-hermes/SOUL.md", "💻 Identidad de Hermes — SOUL.md"),
         (f"{BASE}/dual-boot/windows/LEEME-comun.md", "💻 Dual boot — Estado compartido · LEEME-comun.md"),
         (f"{BASE}/dual-boot/windows/LEEME-WINDOWS.md", "💻 Dual boot — Windows · LEEME-WINDOWS.md"),
         (f"{BASE}/dual-boot/windows/PARA-WINDOWS-motor-fusion.md", "💻 Dual boot — Motor de fusión · PARA-WINDOWS-motor-fusion.md"),
         (f"{BASE}/dual-boot/windows/PARA-WINDOWS-ajustes-linux.md", "💻 Dual boot — Ajustes de Linux en Windows · PARA-WINDOWS-ajustes-linux.md"),
         (f"{BASE}/dual-boot/windows/PARA-WINDOWS-backup.md", "💻 Dual boot — Backup en Windows · PARA-WINDOWS-backup.md"),
         (f"{BASE}/dual-boot/PLAN-convivencia-dual-boot.md", "💻 Dual boot — Plan de convivencia · PLAN-convivencia-dual-boot.md"),
         (f"{BASE}/dual-boot/windows/PARA-WINDOWS-tareas-ntfs.md", "💻 Dual boot — Tareas NTFS en Windows · PARA-WINDOWS-tareas-ntfs.md"),
         (f"{BASE}/dual-boot/windows/whatsapp/LEEME.md", "💻 Dual boot — WhatsApp de Windows · whatsapp-LEEME.md"),
         (f"{BASE}/dual-boot/windows/messages/LEEME.md", "💻 Dual boot — Mensajes de Google en Windows · messages-LEEME.md"),]
if SIN_ESPEJO or not os.path.isdir(VAULT):
    aviso("espejo de Obsidian no comprobado (vault no accesible o --sin-espejo)")
else:
    for orig, nota in NOTAS:
        ruta = f"{VAULT}/{nota}"
        if not os.path.isfile(orig) or not os.path.isfile(ruta):
            aviso(f"nota del espejo ausente: {nota}")
            continue
        a = open(orig, encoding="utf-8").read().splitlines()
        b = open(ruta, encoding="utf-8").read().splitlines()
        while b and b[0] == "":
            b = b[1:]
        check(a == b, f"nota del vault desfasada: {nota}")
    # Notas del equipo Windows: viven en su propia carpeta del vault (Hermes-win/)
    NOTAS_WIN = [(f"{HOME}/Config/Hermes-Win/AGENTS-WIN.md",
                  "💻 Manual de Hermes en Windows — AGENTS-WIN.md"),
                 (f"{HOME}/Config/Hermes-Win/SISTEMA-WINDOWS.md",
                  "💻 Sistema — Inventario del equipo en Windows · SISTEMA-WINDOWS.md")]
    VAULT_WIN = f"{VAULT}/../Hermes-win"
    for orig, nota in NOTAS_WIN:
        ruta = f"{VAULT_WIN}/{nota}"
        if not os.path.isfile(orig) or not os.path.isfile(ruta):
            aviso(f"nota del espejo ausente: {nota}")
            continue
        a = open(orig, encoding="utf-8").read().splitlines()
        b = open(ruta, encoding="utf-8").read().splitlines()
        while b and b[0] == "":
            b = b[1:]
        check(a == b, f"nota del vault desfasada: {nota}")
    # enlaces internos de los índices (manuales de Linux y de Windows)
    import urllib.parse
    for carpeta in ("Hermes", "Hermes-win", "OpenCode", "OpenCode-win"):
        raiz = f"{VAULT}/../{carpeta}"
        indice = f"{raiz}/💻 README.md"
        if not os.path.isfile(indice):
            continue
        malos = []
        for m in re.finditer(r"\]\(([^)]+)\)", open(indice, encoding="utf-8").read()):
            p = urllib.parse.unquote(m.group(1))
            if p.startswith(("http", "#")):
                continue
            ruta, _, ancla = p.partition("#")
            if not ruta:
                continue
            destino = f"{raiz}/{ruta if ruta.endswith('.md') else ruta + '.md'}"
            if not os.path.exists(destino):
                malos.append(p)
            elif ancla:
                # el ancla debe corresponder a un encabezado real de la nota (slug estilo Obsidian)
                def _slug(t):
                    t = re.sub(r"[^\w\s-]", "", t.strip().lower())
                    return re.sub(r"\s+", "-", t)
                titulos = {_slug(l.lstrip("#").strip())
                           for l in open(destino, encoding="utf-8").read().splitlines()
                           if l.startswith("#")}
                if ancla not in titulos:
                    malos.append(p)
        check(not malos, f"enlaces rotos en el índice del vault ({carpeta}): {malos}")

# ─── 9. Copias del manual (canónica y saneada) ───
for p in (f"{BASE}/sesion-hermes/AGENTS.md", f"{HOME}/Documentos/dotfiles/hermes/AGENTS.md"):
    if os.path.isfile(p):
        check(open(p, encoding="utf-8").read() == MAN, f"copia del manual desfasada: {p}")
    else:
        aviso(f"copia del manual ausente: {p}")

# ─── 10. El tarball más reciente no es anterior al manual ───
tarballs = sorted(sh(f"ls {BASE}/backups/hermes/hermes-backup-*.tar.gz 2>/dev/null").split())
if tarballs:
    check(os.path.getmtime(tarballs[-1]) > os.path.getmtime(MANUAL),
          "el último tarball es anterior a la última edición del manual (¿backup pendiente?)")
else:
    aviso("sin tarballs en backups/hermes/")

# ─── 11. Versión viva, software, cron, plugins y memorias ───
# Sin este bloque, «SIN DESFASES» convivía con un manual que citaba la versión anterior:
# el hueco lo destapó el Hermes de Windows el 13/12/2026. Los tokens que importan
# (versión, commit, kernel, límites) se exigen LITERALES y completos, nunca con citado(),
# que casa por subcadena y da por documentado cualquier cosa.
SIS = f"{BASE}/SISTEMA-CACHYOS.md"
SIS_TXT = open(SIS, encoding="utf-8").read() if os.path.isfile(SIS) else ""
if not SIS_TXT:
    aviso(f"no encuentro {SIS}: no se comprueban software ni kernel")

ver = sh("hermes --version 2>/dev/null")
mver = re.search(r"Hermes Agent (v[\d.]+)\s*\([^)]*\)\s*·\s*(\S+)\s*·\s*local\s+([0-9a-f]{7,40})", ver)
if not mver:
    aviso(f"no pude leer 'hermes --version' (¿binario fuera del PATH?): {ver.strip()[:80]}")
else:
    vtag, vcanal, vcommit = mver.groups()
    check(vtag in MAN, f"versión instalada {vtag} no citada en el manual")
    check(vcommit in MAN, f"commit instalado {vcommit} no citado en el manual")
    head = sh(f"git -C {HERMES}/hermes-agent rev-parse --short=10 HEAD").strip()
    if head:
        check(vcommit.startswith(head), f"commit del clon ({head}) != commit instalado ({vcommit})")
        archivado = f"{BASE}/parches/ctrl-q-{head}.patch"
        vivo = f"{BASE}/parches/ctrl-q-corta-audio.patch"
        check(os.path.isfile(archivado), f"falta el parche archivado por commit: parches/ctrl-q-{head}.patch")
        if os.path.isfile(archivado) and os.path.isfile(vivo):
            check(open(archivado, "rb").read() == open(vivo, "rb").read(),
                  "el parche archivado por commit no es idéntico a parches/ctrl-q-corta-audio.patch")
    else:
        aviso("no pude leer HEAD del clon de hermes-agent")

# Python del instalador y Node (los declara SISTEMA-CACHYOS.md)
tools = f"{HERMES}/tools"
pys = sorted(d for d in (os.listdir(tools) if os.path.isdir(tools) else [])
             if d.startswith("python-") and os.path.isfile(f"{tools}/{d}/bin/python3"))
if pys:
    pyv = subprocess.run([f"{tools}/{pys[-1]}/bin/python3", "--version"],
                         capture_output=True, text=True).stdout.split()[-1]
    if SIS_TXT:
        check(pyv in SIS_TXT, f"Python del instalador {pyv} no citado en SISTEMA-CACHYOS.md")
else:
    aviso("no encuentro el python del instalador en ~/.hermes/tools/")
node = sh("node --version").strip().lstrip("v")
if node and SIS_TXT:
    check(node in SIS_TXT, f"Node {node} no citado en SISTEMA-CACHYOS.md")
elif not node:
    aviso("node no está en el PATH: no se comprueba su versión")

# Cron: recuento documentado y nombre de cada tarea (deshabilitadas incluidas)
jobs_f = f"{HERMES}/cron/jobs.json"
if os.path.isfile(jobs_f):
    try:
        jobs = json.load(open(jobs_f, encoding="utf-8"))
        jobs = jobs if isinstance(jobs, list) else jobs.get("jobs", [])
        activas = sum(1 for j in jobs if j.get("enabled"))
        check(f"{len(jobs)} tareas programadas ({activas} activas)" in MAN,
              f"cron: «{len(jobs)} tareas programadas ({activas} activas)» no aparece así en el manual")
        for j in jobs:
            nombre = j.get("name") or j.get("id") or "?"
            check(nombre in MAN, f"tarea de cron no citada en el manual: {nombre}")
    except Exception as e:
        aviso(f"cron/jobs.json ilegible: {e}")
else:
    aviso("no encuentro cron/jobs.json: no se comprueba el cron")

# Plugins instalados (cada carpeta de ~/.hermes/plugins/)
plugs = f"{HERMES}/plugins"
if os.path.isdir(plugs):
    for d in sorted(os.listdir(plugs)):
        if d.startswith(".") or not os.path.isdir(f"{plugs}/{d}"):
            continue
        check(d in MAN, f"plugin instalado no citado en el manual: {d}")

# Memorias: límites de config.yaml citados y no desbordados
mm = {}
if os.path.isfile(cfg):
    mm = dict(re.findall(r"^\s*(memory_char_limit|user_char_limit):\s*(\d+)", open(cfg, encoding="utf-8").read(), re.M))
for k, v in mm.items():
    check(v in MAN, f"límite {k}: {v} no citado en el manual")
for nom, clave in (("MEMORY.md", "memory_char_limit"), ("USER.md", "user_char_limit")):
    f_mem = f"{HERMES}/memories/{nom}"
    if os.path.isfile(f_mem) and clave in mm:
        n = len(open(f_mem, encoding="utf-8").read())
        check(n <= int(mm[clave]), f"{nom} ocupa {n} chars y el tope es {mm[clave]}")

# Kernel vivo frente al inventario del equipo
kern = sh("uname -r").strip()
if kern and SIS_TXT:
    check(kern in SIS_TXT, f"kernel vivo {kern} no citado en SISTEMA-CACHYOS.md")

# ─── Informe ───
if JSON_OUT:
    print(json.dumps({"ok": ok, "fallos": fallos, "avisos": avisos}, ensure_ascii=False, indent=2))
else:
    for a in avisos:
        print(f"   ⚠️  {a}")
    if fallos:
        print(f"\n❌ {len(fallos)} desfase(s) entre el manual y la configuración viva:")
        for f in fallos:
            print(f"   - {f}")
        print(f"\n   ({ok} comprobaciones correctas)")
    else:
        print(f"✅ SIN DESFASES ({ok} comprobaciones): manual, espejo, copias y sistema coherentes")
sys.exit(1 if fallos else 0)
