#!/usr/bin/env bash
# pre-commit-secretos.sh — aborta el commit si lo preparado lleva credenciales.
#
# Por qué existe: el 01/12/2026 GitHub Push Protection rechazó un push entero
# porque `hermes/sesion-hermes/config.yaml` llevaba el client_secret del MCP de
# Gmail. Días antes se había publicado un refresh_token de Google Drive.
#
# Instalación (una vez por clon):
#   ln -sf ../../scripts/pre-commit-secretos.sh .git/hooks/pre-commit
#
# Para saltarlo en un caso justificado: git commit --no-verify
set -uo pipefail

PATRONES='GOCSPX-[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{35}|[0-9]{10,}-[a-z0-9]{25,}\.apps\.googleusercontent\.com|gh[pousr]_[A-Za-z0-9]{30,}|xox[baprs]-[0-9A-Za-z-]{10,}|BEGIN [A-Z ]*PRIVATE KEY-----|sk-ant-[A-Za-z0-9_-]{40,}|sk-(proj-)?[A-Za-z0-9]{40,}|"refresh_token"[[:space:]]*:[[:space:]]*"[A-Za-z0-9_/+-]{20,}"'

hallados=$(git diff --cached -U0 --diff-filter=ACM | grep -E '^\+' | grep -vE '^\+\+\+' | grep -Eo "$PATRONES" | sort -u || true)

if [ -n "$hallados" ]; then
    echo "" >&2
    echo "❌ COMMIT BLOQUEADO: hay credenciales en el área de preparación." >&2
    echo "   Patrones detectados:" >&2
    echo "$hallados" | sed -E 's/^(.{8}).*/\1…/' | sed 's/^/     · /' >&2
    echo "" >&2
    echo "   Sustituye el valor por un placeholder (REDACTADO-EN-DOTFILES) y" >&2
    echo "   vuelve a preparar el fichero. Si es un falso positivo, usa:" >&2
    echo "   git commit --no-verify" >&2
    echo "" >&2
    exit 1
fi
exit 0
