#!/usr/bin/env bash
# configurar-perfiles-zsh.sh - Añade/actualiza las funciones de perfil de OpenCode
# en ~/.zshrc de forma idempotente.
#
# Funciones que gestiona (dentro de un bloque marcado):
#   opencode-local / ocv-local   → perfil local con Strata (STRATA=1)
#   opencode-cloud / ocv-cloud   → perfil cloud (sin modelo local)
#
# - Hace copia de seguridad de ~/.zshrc antes de modificarlo.
# - Si el bloque ya existe, lo reemplaza (no duplica).
# - Si no existe, lo añade al final.
# - No toca `ocv` ni ninguna otra función.
#
# Uso: bash ~/.config/opencode/configurar-perfiles-zsh.sh [--check]
set -euo pipefail

ZSHRC="${ZSHRC:-$HOME/.zshrc}"
MODO="${1:-aplicar}"

python3 - "$ZSHRC" "$MODO" <<'PY'
import datetime
import os
import sys

zshrc = sys.argv[1]
modo = sys.argv[2]

inicio = "# >>> opencode perfiles locales >>>"
fin = "# <<< opencode perfiles locales <<<"

bloque = inicio + """
# Generado por configurar-perfiles-zsh.sh (rev. 16/11/2026). No editar a mano.
function opencode-local() {
    STRATA=1 OPENCODE_CONFIG="$HOME/.config/opencode/opencode-local.json" opencode "$@"
}

function ocv-local() {
    script -q -f -c "STRATA=1 OPENCODE_CONFIG=$HOME/.config/opencode/opencode-local.json REAL_OPENCODE=/usr/bin/opencode /home/antonio/.local/bin/opencode $*" /dev/null 2>&1
}

function opencode-cloud() {
    OPENCODE_CONFIG="$HOME/.config/opencode/opencode-cloud.json" SKIP_LMSTUDIO=1 opencode "$@"
}

function ocv-cloud() {
    script -q -f -c "OPENCODE_CONFIG=$HOME/.config/opencode/opencode-cloud.json SKIP_LMSTUDIO=1 REAL_OPENCODE=/usr/bin/opencode /home/antonio/.local/bin/opencode $*" /dev/null 2>&1
}
""" + fin

texto = ""
if os.path.exists(zshrc):
    texto = open(zshrc, encoding="utf-8").read()

if inicio in texto and fin in texto:
    a = texto.index(inicio)
    b = texto.index(fin, a) + len(fin)
    actual = texto[a:b]
    if actual == bloque:
        print("zshrc: bloque ya actualizado, sin cambios")
        sys.exit(0)
    if modo == "--check":
        print("zshrc: el bloque existe pero está desfasado")
        sys.exit(2)
    nuevo = texto[:a] + bloque + texto[b:]
    accion = "bloque actualizado"
else:
    if modo == "--check":
        print("zshrc: falta el bloque de perfiles")
        sys.exit(2)
    nuevo = (texto.rstrip("\n") + "\n\n" if texto else "") + bloque + "\n"
    accion = "bloque añadido"

if modo == "--check":
    sys.exit(2)

directorio = os.path.dirname(zshrc)
if directorio:
    os.makedirs(directorio, exist_ok=True)
if texto:
    sello = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    open(f"{zshrc}.bak-{sello}", "w", encoding="utf-8").write(texto)
open(zshrc, "w", encoding="utf-8").write(nuevo)
print(f"zshrc: {accion}")
PY
