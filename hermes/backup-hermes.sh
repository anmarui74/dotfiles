#!/usr/bin/env bash
# backup-hermes.sh — Backup de Hermes Agent (configuración, datos, skills y credenciales)
# Genera tarball con restore.sh dentro; respaldo canónico en sesion-hermes/.
# Puntos del esquema (ver ~/Config/hermes/AGENTS.md):
#   - ~/.hermes/ es la configuración ACTIVA
#   - ~/Config/hermes/ es la copia de SEGURIDAD (instalación desde limpio)
#   - ~/Config/hermes/backups/hermes/ → tarballs hermes-backup-*.tar.gz
#   - ~/Config/hermes/sesion-hermes/ → respaldo canónico + instalador desde limpio
#   - Credenciales (.env, auth.json y las de Google) dentro del tarball con permisos 600
#   - Copia saneada en ~/Documentos/dotfiles/hermes/ SIN claves de API
set -euo pipefail

HERMES_ACTIVO="${HERMES_HOME:-$HOME/.hermes}"
BACKUP_BASE="$HOME/Config/hermes"
BACKUP_DIR="$BACKUP_BASE/backups/hermes"
SESION_DIR="$BACKUP_BASE/sesion-hermes"
DOTFILES_DIR="$HOME/Documentos/dotfiles"
DOTFILES_HERMES="$DOTFILES_DIR/hermes"
DATE="$(date +%Y%m%d-%H%M%S)"
NAME="hermes-backup-${DATE}"
ROOT="${BACKUP_DIR}/${NAME}"
RETENTION_DAYS="${LOG_RETENTION_DAYS:-30}"

# El respaldo es SIEMPRE del perfil activo de Antonio (~/.hermes). Si HERMES_HOME
# apunta a un perfil secundario (~/.hermes/profiles/<name>), se aborta para no
# generar un tarball con la configuración equivocada (salvo autorización explícita).
if [ "$(readlink -f "$HERMES_ACTIVO")" != "$(readlink -f "$HOME/.hermes")" ] && [ "${SYNC_PERMITIR_PERFIL:-0}" != "1" ]; then
    echo "❌ backup-hermes: HERMES_HOME apunta a $HERMES_ACTIVO, no a $HOME/.hermes (perfil secundario). Backup ABORTADO." >&2
    exit 3
fi

echo "=== Backup Hermes Agent - $(date '+%d/%m/%Y %H:%M') ==="

# ─── 0. VERIFICACIÓN OBLIGATORIA (si falla, se ABORTA el backup) ───
if [ -f "$BACKUP_BASE/check-setup-completo.sh" ]; then
    echo "🔍 Verificando setup (check-setup-completo.sh)..."
    if bash "$BACKUP_BASE/check-setup-completo.sh"; then
        echo "✅ Setup verificado. Continuando backup..."
    else
        echo ""
        echo "❌❌❌ VERIFICACIÓN DEL SETUP FALLIDA ❌❌❌"
        echo "   El esquema de backup no está correcto/completo."
        echo "   Corrige el setup ANTES del backup (ver ~/Config/hermes/AGENTS.md)."
        echo "   Backup ABORTADO para no guardar un setup defectuoso."
        exit 1
    fi
else
    echo "⚠️  check-setup-completo.sh no encontrado en ${BACKUP_BASE}"
fi

mkdir -p "${BACKUP_DIR}" "${ROOT}"
chmod 700 "${BACKUP_DIR}" 2>/dev/null || true

# ─── 1. Refrescar respaldo canónico (sesion-hermes) ───
echo "🔄 Refrescando respaldo canónico en sesion-hermes/..."
mkdir -p "${SESION_DIR}"
chmod 700 "${SESION_DIR}" 2>/dev/null || true
for f in config.yaml .env auth.json SOUL.md; do
    if [ -f "${HERMES_ACTIVO}/${f}" ]; then
        cp -p "${HERMES_ACTIVO}/${f}" "${SESION_DIR}/${f}"
    fi
done
for s in backup-hermes.sh sync-hermes.sh check-setup-completo.sh bootstrap-hermes.sh \
         hermes-modelos-viables.sh hermes-modelos-viables.py hermes-parche-ctrlq.sh \
         lm-studio-watchdog.sh hermes-nvidia-aliases.sh hermes-nvidia-aliases.py \
         hermes-auditoria-manual.sh hermes-auditoria-manual.py \
         espejo-vault.sh espejo-vault.py \
         lm-studio-gui.sh lm-studio-gui-run.sh; do
    if [ -f "${BACKUP_BASE}/${s}" ]; then
        cp -p "${BACKUP_BASE}/${s}" "${SESION_DIR}/${s}"
    fi
done
# Documento de reglas del esquema (vive en la raíz de Config/hermes, no en ~/.hermes)
if [ -f "${BACKUP_BASE}/AGENTS.md" ]; then
    cp -p "${BACKUP_BASE}/AGENTS.md" "${SESION_DIR}/AGENTS.md"
fi
# Copia de respaldo legible de la documentación de configuración
# (documentos/ = copias; el original de cada uno sigue en su ruta de siempre)
DOCS_DIR="${BACKUP_BASE}/documentos"
mkdir -p "${DOCS_DIR}"
for f in AGENTS.md SISTEMA-CACHYOS.md; do
    if [ -f "${BACKUP_BASE}/${f}" ]; then
        cp -p "${BACKUP_BASE}/${f}" "${DOCS_DIR}/${f}"
    fi
done
if [ -f "${HERMES_ACTIVO}/SOUL.md" ]; then
    cp -p "${HERMES_ACTIVO}/SOUL.md" "${DOCS_DIR}/SOUL.md"
fi
if [ -d "${BACKUP_BASE}/dual-boot/windows" ]; then
    mkdir -p "${DOCS_DIR}/dual-boot"
    rsync -a --delete --include='*/' --include='*.md' --exclude='*' \
          "${BACKUP_BASE}/dual-boot/windows/" "${DOCS_DIR}/dual-boot/"
fi
echo "   📄 documentos/ actualizado (copia de la documentación de configuración)"
# Scripts del esquema dual boot (Linux ↔ Windows)
if [ -d "${BACKUP_BASE}/dual-boot" ]; then
    rsync -a --delete "${BACKUP_BASE}/dual-boot/" "${SESION_DIR}/dual-boot/"
fi
# Herramientas del esquema: parches locales del CLI y unidades systemd de usuario propias
for d in parches units; do
    if [ -d "${BACKUP_BASE}/${d}" ]; then
        rsync -a --delete "${BACKUP_BASE}/${d}/" "${SESION_DIR}/${d}/"
    fi
done
find "${SESION_DIR}" -maxdepth 1 -type f \( -name '.env' -o -name 'auth.json' \) -exec chmod 600 {} + 2>/dev/null || true

# ─── 2. Archivos sueltos de configuración ───
echo "📦 Copiando configuración desde ${HERMES_ACTIVO}/..."
for f in config.yaml SOUL.md install_id channel_directory.json shell-hooks-allowlist.json; do
    if [ -f "${HERMES_ACTIVO}/${f}" ]; then
        cp -p "${HERMES_ACTIVO}/${f}" "${ROOT}/${f}"
    fi
done

# ─── 3. Directorios de datos (whitelist: solo datos/config, nunca binarios) ───
# Excluido a propósito: cache/, installs/, tools/, hermes-agent/ (clon git, ~3 GB),
# state.db + sessions/ (histórico de conversaciones), logs/, imagen y audio cache,
# runtime/, sandboxes/, terminal-sessions/, clones temporales.
for d in skills plugins memories notas hooks agent-hooks skins tui-widgets desktop-plugins pets scripts; do
    if [ -d "${HERMES_ACTIVO}/${d}" ]; then
        rsync -a --delete --exclude='*.lock' --exclude='*.sock' --exclude='*.pid' \
              --exclude='__pycache__/' --exclude='*.pyc' \
              "${HERMES_ACTIVO}/${d}/" "${ROOT}/${d}/"
    fi
done

# `scripts/` es el código propio del perfil (puentes de los cronjobs, centinela de los mensajes
# semanales, enviadores de correo): si falta, una restauración deja los cronjobs apuntando a un
# fichero inexistente. Los del esquema (~/Config/hermes/) van aparte, en esquema/ y sesion-hermes/.
if [ -d "${HERMES_ACTIVO}/scripts" ]; then
    rsync -a --delete --exclude='__pycache__/' --exclude='*.pyc' \
          "${HERMES_ACTIVO}/scripts/" "${SESION_DIR}/scripts/"
    echo "   ✅ scripts/ del perfil incluido (tarball + sesion-hermes)"
fi

# Credencial del Portal Nous (access/refresh token) — se respalda, pero NO va a dotfiles
if [ -d "${HERMES_ACTIVO}/shared" ]; then
    rsync -a --exclude='*.lock' "${HERMES_ACTIVO}/shared/" "${ROOT}/shared/"
    echo "   ✅ shared/ (auth del Portal Nous) incluido"
fi

# Trabajos programados (sin la BD de ejecuciones, que es runtime)
if [ -d "${HERMES_ACTIVO}/cron" ]; then
    rsync -a --delete --exclude='executions.db' --exclude='*.lock' --exclude='*.sock' \
          --exclude='ticker_*' "${HERMES_ACTIVO}/cron/" "${ROOT}/cron/"
fi

# Tablero kanban (datos, no runtime): copia consistente si hay sqlite3
if [ -f "${HERMES_ACTIVO}/kanban.db" ]; then
    if command -v sqlite3 >/dev/null 2>&1; then
        sqlite3 "${HERMES_ACTIVO}/kanban.db" ".backup '${ROOT}/kanban.db'"
    else
        cp -p "${HERMES_ACTIVO}/kanban.db" "${ROOT}/kanban.db"
    fi
    echo "   ✅ kanban.db incluido"
fi

# ─── 4. Credenciales (auth.json, .env y las de Google) — van SOLO en el tarball, permisos 600 ───
mkdir -p "${ROOT}/credenciales"
chmod 700 "${ROOT}/credenciales"
# Las de Google son imprescindibles: sin google_token.json no hay Gmail, Calendar ni Drive, y sin
# google_client_secret.json no se puede volver a consentir. gmail-app-password.txt es el plan B SMTP.
for c in .env auth.json google_token.json google_client_secret.json gmail-app-password.txt; do
    if [ -f "${HERMES_ACTIVO}/${c}" ]; then
        cp -p "${HERMES_ACTIVO}/${c}" "${ROOT}/credenciales/${c}"
        chmod 600 "${ROOT}/credenciales/${c}"
        echo "   ✅ credenciales/${c} incluido"
    else
        echo "   ℹ️  ${c} no presente (se omite)"
    fi
done

# ─── 5. Extras fuera de ~/.hermes (stack de voz local) ───
mkdir -p "${ROOT}/extras/bin" "${SESION_DIR}/extras/bin"
EXTRAS=0
for x in kokoro-tts whisper-stt whisper-cli speak-kokoro speak-kokoro-gpu hermes-voz \
         hermes-ready-notify.sh; do
    if [ -f "$HOME/.local/bin/${x}" ]; then
        cp -p "$HOME/.local/bin/${x}" "${ROOT}/extras/bin/${x}"
        cp -p "$HOME/.local/bin/${x}" "${SESION_DIR}/extras/bin/${x}"
        EXTRAS=$((EXTRAS+1))
    fi
done
echo "   ✅ ${EXTRAS} scripts de ~/.local/bin incluidos (tarball + sesion-hermes)"

# ─── 5b. Herramientas del esquema (parche del CLI, unidades, utilidades) ───
# En el tarball van bajo esquema/ para que una restauración pueda reponer el parche
# local del CLI, las unidades systemd de usuario y los atajos de ~/.local/bin sin
# depender de que ~/Config/hermes siga existiendo.
mkdir -p "${ROOT}/esquema"
for s in backup-hermes.sh sync-hermes.sh check-setup-completo.sh bootstrap-hermes.sh \
         setup-hermes-completo.sh \
         hermes-parche-ctrlq.sh lm-studio-watchdog.sh hermes-nvidia-aliases.sh \
         hermes-nvidia-aliases.py hermes-modelos-viables.sh hermes-modelos-viables.py \
         hermes-auditoria-manual.sh hermes-auditoria-manual.py \
         hermes-cierre-notify.sh hermes-cierre-apagado.sh \
         espejo-vault.sh espejo-vault.py \
         lm-studio-gui.sh lm-studio-gui-run.sh instalar-stack-voz.sh \
         hermes-rescate-gpu.py instalar-rescate-gpu.sh \
         AGENTS.md; do
    if [ -f "${BACKUP_BASE}/${s}" ]; then
        cp -p "${BACKUP_BASE}/${s}" "${ROOT}/esquema/${s}"
    fi
done
# dual-boot va al tarball para que una restauración con SOLO el tarball reponga
# también sus unidades y scripts (el restore.sh enlaza ~/.local/bin/hermes-dual-sync).
for d in parches units dual-boot; do
    if [ -d "${BACKUP_BASE}/${d}" ]; then
        rsync -a "${BACKUP_BASE}/${d}/" "${ROOT}/esquema/${d}/"
    fi
done
echo "   ✅ esquema/ incluido (parche Ctrl+Q, unidades systemd, utilidades, dual-boot)"

# ─── 6. INFO.txt (trazabilidad del contenido y de la versión) ───
{
    echo "Backup: ${NAME}"
    echo "Fecha:  $(date '+%d/%m/%Y %H:%M:%S')"
    echo "HERMES_HOME: ${HERMES_ACTIVO}"
    hermes --version 2>/dev/null | head -3 || true
    echo ""
    echo "Contenido (nivel raíz):"
    ( cd "${ROOT}" && find . -maxdepth 1 -mindepth 1 | sort )
} > "${ROOT}/INFO.txt"

# ─── 7. Generar restore.sh dentro del backup ───
echo "🔧 Creando restore.sh..."
cat > "${ROOT}/${NAME}-restore.sh" << 'RESTORE_EOF'
#!/usr/bin/env bash
# Restaurar Hermes Agent desde backup - generado por backup-hermes.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_DIR="${SCRIPT_DIR}"
DEST_HOME="${HERMES_HOME:-$HOME/.hermes}"
LOCAL_BIN="$HOME/.local/bin"

echo "=== Restaurando Hermes Agent ==="
echo "Fuente:  $SOURCE_DIR"
echo "Destino: $DEST_HOME"
echo ""

if [ ! -d "$SOURCE_DIR" ]; then
    echo "❌ ERROR: directorio de backup no encontrado: $SOURCE_DIR"
    exit 1
fi

mkdir -p "$DEST_HOME"

# Configuración y datos (excluyendo el propio restore.sh, el instalador, las credenciales
# y esquema/, que va a ~/Config/hermes y se repone más abajo)
rsync -a --exclude='*-restore.sh' --exclude='setup-hermes-completo.sh' \
      --exclude='credenciales/' --exclude='extras/' --exclude='INFO.txt' \
      --exclude='esquema/' \
      "$SOURCE_DIR/" "$DEST_HOME/."

# Credenciales a su ubicación original, con permisos 600
if [ -f "${SOURCE_DIR}/credenciales/.env" ]; then
    cp "${SOURCE_DIR}/credenciales/.env" "$DEST_HOME/.env"
    chmod 600 "$DEST_HOME/.env"
    echo "✅ .env restaurado en $DEST_HOME/"
fi
if [ -f "${SOURCE_DIR}/credenciales/auth.json" ]; then
    cp "${SOURCE_DIR}/credenciales/auth.json" "$DEST_HOME/auth.json"
    chmod 600 "$DEST_HOME/auth.json"
    echo "✅ auth.json restaurado en $DEST_HOME/"
fi
# Credenciales de Google (token OAuth, cliente y contraseña de aplicación del plan B SMTP)
for g in google_token.json google_client_secret.json gmail-app-password.txt; do
    if [ -f "${SOURCE_DIR}/credenciales/${g}" ]; then
        cp "${SOURCE_DIR}/credenciales/${g}" "$DEST_HOME/${g}"
        chmod 600 "$DEST_HOME/${g}"
        echo "✅ ${g} restaurado en $DEST_HOME/"
    fi
done

# Scripts extra (voz local) a ~/.local/bin
if [ -d "${SOURCE_DIR}/extras/bin" ]; then
    mkdir -p "$LOCAL_BIN"
    cp -f "${SOURCE_DIR}/extras/bin/"* "$LOCAL_BIN/" 2>/dev/null || true
    chmod +x "$LOCAL_BIN/"* 2>/dev/null || true
    echo "✅ Scripts de voz restaurados en $LOCAL_BIN/"
fi

# Herramientas del esquema (esquema/ del tarball): parche local del CLI, unidades systemd
# de usuario y atajos. Sin esto, la restauración dejaría Hermes sin Ctrl+Q y sin sus
# servicios propios (LM Studio, alias NVIDIA, backup, aviso de arranque, espejo del vault).
BASE_ESQUEMA="$HOME/Config/hermes"
if [ -d "${SOURCE_DIR}/esquema" ]; then
    mkdir -p "$BASE_ESQUEMA" "$LOCAL_BIN"
    rsync -a "${SOURCE_DIR}/esquema/" "$BASE_ESQUEMA/"
    chmod +x "$BASE_ESQUEMA"/*.sh 2>/dev/null || true
    ln -sfn "$BASE_ESQUEMA/dual-boot/hermes-dual-sync.sh" "$LOCAL_BIN/hermes-dual-sync"
    ln -sfn "$BASE_ESQUEMA/hermes-modelos-viables.sh" "$LOCAL_BIN/hermes-modelos-viables"
    ln -sfn "$BASE_ESQUEMA/hermes-auditoria-manual.sh" "$LOCAL_BIN/hermes-auditoria-manual"
    ln -sfn "$BASE_ESQUEMA/hermes-nvidia-aliases.sh" "$LOCAL_BIN/hermes-nvidia-aliases"
    ln -sfn "$BASE_ESQUEMA/hermes-parche-ctrlq.sh" "$LOCAL_BIN/hermes-parche-ctrlq"
    ln -sfn "$BASE_ESQUEMA/lm-studio-watchdog.sh" "$LOCAL_BIN/lm-studio-watchdog"
    ln -sfn "$BASE_ESQUEMA/lm-studio-gui.sh" "$LOCAL_BIN/lm-studio-gui"
    ln -sfn "$BASE_ESQUEMA/lm-studio-gui-run.sh" "$LOCAL_BIN/lm-studio-gui-run"
    ln -sfn "$BASE_ESQUEMA/espejo-vault.sh" "$LOCAL_BIN/espejo-vault"
    ln -sfn "$BASE_ESQUEMA/hermes-cierre-notify.sh" "$LOCAL_BIN/hermes-cierre-notify.sh"
    ln -sfn "$BASE_ESQUEMA/hermes-cierre-apagado.sh" "$LOCAL_BIN/hermes-cierre-apagado.sh"
    echo "✅ Esquema restaurado en $BASE_ESQUEMA (atajos en $LOCAL_BIN)"

    if [ -d "${BASE_ESQUEMA}/units" ]; then
        mkdir -p "$HOME/.config/systemd/user"
        cp -f "${BASE_ESQUEMA}/units/"*.service "${BASE_ESQUEMA}/units/"*.timer \
              "${BASE_ESQUEMA}/units/"*.path "$HOME/.config/systemd/user/" 2>/dev/null || true
        systemctl --user daemon-reload 2>/dev/null || true
        echo "✅ Unidades systemd de usuario copiadas (revisa con: systemctl --user list-unit-files 'hermes*' 'lm-studio*')"
        echo "   OJO: hermes-rescate-gpu.{service,timer} son unidades de SISTEMA (necesitan root)."
        echo "        Tras restaurar: sudo ~/Config/hermes/instalar-rescate-gpu.sh"
    fi

    # Parche local del CLI: Ctrl+Q corta la locución sin interrumpir el turno
    if [ -x "$LOCAL_BIN/hermes-parche-ctrlq" ] && [ -d "$DEST_HOME/hermes-agent/.git" ]; then
        if "$LOCAL_BIN/hermes-parche-ctrlq" aplicar; then
            echo "✅ Parche Ctrl+Q aplicado"
        else
            echo "⚠️  No se pudo aplicar el parche Ctrl+Q: revisa '$LOCAL_BIN/hermes-parche-ctrlq estado'"
        fi
    else
        echo "⚠️  Parche Ctrl+Q sin aplicar (falta el repo en $DEST_HOME/hermes-agent o el aplicador)"
    fi
fi

echo ""
echo "🔎 Verificando archivos críticos..."
FALTA=0
for f in config.yaml .env auth.json SOUL.md memories/MEMORY.md; do
    if [ -e "$DEST_HOME/$f" ]; then
        echo "   ✅ $f"
    else
        echo "   ⚠️  falta $f"
        FALTA=1
    fi
done

echo ""
echo "🔎 Comprobando el parche del CLI..."
if [ -x "$LOCAL_BIN/hermes-parche-ctrlq" ]; then
    "$LOCAL_BIN/hermes-parche-ctrlq" estado || true
fi

echo ""
if [ "$FALTA" -eq 0 ]; then
    echo "✅ Restauración completada en $DEST_HOME"
    echo "   1. 'hermes doctor' para validar el entorno."
    echo "   2. Reinicia Hermes: el parche de Ctrl+Q no entra en sesiones ya abiertas."
    echo "   3. Habilita los servicios que necesites:"
    echo "      systemctl --user enable --now hermes-sync.timer lm-studio-watchdog.timer hermes-nvidia-aliases.path hermes-espejo-vault.path hermes-auto-update.timer hermes-cierre-notify.service hermes-cierre-apagado.service"
else
    echo "⚠️  Restauración incompleta: revisa los avisos de arriba."
fi
RESTORE_EOF

chmod +x "${ROOT}/${NAME}-restore.sh"
echo "   ✅ restore.sh creado"

# ─── 8. Copiar el instalador desde limpio (única copia en disco: sesion-hermes/) ───
if [ -f "${SESION_DIR}/setup-hermes-completo.sh" ]; then
    cp "${SESION_DIR}/setup-hermes-completo.sh" "${ROOT}/setup-hermes-completo.sh"
    echo "   ✅ setup-hermes-completo.sh incluido"
else
    echo "   ⚠️  setup-hermes-completo.sh no encontrado en sesion-hermes/"
fi

# ─── 9. Tarball (umask 077 + 600: dentro van las credenciales en claro) ───
echo ""
echo "📦 Creando tarball..."
( cd "${ROOT}" && umask 077 && tar -czf "${BACKUP_DIR}/${NAME}.tar.gz" . )
chmod 600 "${BACKUP_DIR}/${NAME}.tar.gz" 2>/dev/null || true
BACKUP_SIZE="$(du -h "${BACKUP_DIR}/${NAME}.tar.gz" | cut -f1)"
echo "   ✅ Tarball creado (${BACKUP_SIZE}): ${BACKUP_DIR}/${NAME}.tar.gz"

# ─── 10. Limpiar directorio temporal ───
rm -rf "${ROOT}"

# ─── 11. Retención: borrar tarballs de más de N días (LOG_RETENTION_DAYS, 30 por defecto) ───
echo ""
echo "🧹 Aplicando retención (${RETENTION_DAYS} días)..."
OLD="$(find "${BACKUP_DIR}" -maxdepth 1 -name 'hermes-*.tar.gz' -mtime +"${RETENTION_DAYS}" 2>/dev/null | wc -l)"
if [ "${OLD}" -gt 0 ]; then
    find "${BACKUP_DIR}" -maxdepth 1 -name 'hermes-*.tar.gz' -mtime +"${RETENTION_DAYS}" -delete 2>/dev/null || true
    echo "   🗑️  ${OLD} tarballs antiguos eliminados"
else
    echo "   ✅ No hay tarballs antiguos que eliminar"
fi

# ─── 12. Poda: conservar solo el ÚLTIMO tarball de cada día ───
PODADOS=0
for f in "${BACKUP_DIR}"/hermes-backup-*.tar.gz; do
    [ -f "$f" ] || continue
    DAY="$(basename "$f" | grep -oE '[0-9]{8}' | head -1 || true)"
    [ -n "$DAY" ] || continue
    LAST="$(find "${BACKUP_DIR}" -maxdepth 1 -name "hermes-backup-${DAY}-*.tar.gz" 2>/dev/null | sort | tail -1)"
    if [ -n "$LAST" ] && [ "$f" != "$LAST" ]; then
        rm -f "$f"
        PODADOS=$((PODADOS+1))
    fi
done
echo "   🗂️  ${PODADOS} duplicados del mismo día eliminados"

# ─── 13. Copia en dotfiles (SIN claves de API) ───
if [ -d "${DOTFILES_DIR}" ]; then
    echo ""
    echo "🔐 Sincronizando copia en dotfiles (SIN claves de API)..."
    mkdir -p "${DOTFILES_HERMES}"
    rsync -a --delete --delete-excluded \
      --exclude='backups/' \
      --exclude='logs/' \
      --exclude='SISTEMA-CACHYOS.md' \
      --exclude='AUDITORIA-SEGURIDAD.md' \
      --exclude='credenciales/' \
      --exclude='shared/' \
      --exclude='.env' --exclude='*.env' \
      --exclude='auth.json' \
      --exclude='*.tar.gz' \
      --exclude='*-restore.sh' \
      --exclude='__pycache__/' --exclude='*.pyc' \
      --exclude='*.lock' \
      "${BACKUP_BASE}/" "${DOTFILES_HERMES}/"

    # Purgar cualquier resto con credenciales
    find "${DOTFILES_HERMES}" \( -name '*.tar.gz' -o -name '.env' -o -name 'auth.json' \) -delete 2>/dev/null || true
    rm -rf "${DOTFILES_HERMES}/credenciales" "${DOTFILES_HERMES}/shared" 2>/dev/null || true

    # ─── 13-bis. Redacción de credenciales en la copia PUBLICADA ───
    # El repo de dotfiles es PÚBLICO y GitHub Push Protection rechaza el push
    # entero si encuentra un secreto (pasó el 01/12/2026 con el client_secret
    # del MCP de Gmail). Excluir ficheros no basta: config.yaml se copia tal
    # cual, así que se redactan los valores por NOMBRE de fichero y de clave
    # (nunca patrones sueltos, para no tocar código publicado).
    sanear_dotfiles() {
        local dir="$1"
        [ -d "$dir" ] || return 0
        /usr/bin/python3 - "$dir" <<'PY'
import os, re, sys
root = sys.argv[1]
TXT = "REDACTADO-EN-DOTFILES"
reglas = {
    "config.yaml": [
        (re.compile(r'^(\s*client_secret\s*:\s*)"[^"]*"\s*$', re.M), r'\1"' + TXT + '"'),
        (re.compile(r'^(\s*(?:client_id|api_key|oauth_token|refresh_token)\s*:\s*)"(?!local")[^"]{20,}"\s*$', re.M), r'\1"' + TXT + '"'),
    ],
    "rclone.conf": [
        (re.compile(r'^(client_id\s*=\s*)(?=\S).*$', re.M), r'\1' + TXT),
        (re.compile(r'^(client_secret\s*=\s*)(?=\S).*$', re.M), r'\1' + TXT),
        (re.compile(r'^(token\s*=\s*)(?=\S).*$', re.M), r'\1' + TXT),
    ],
    "setup-rclone.sh": [
        (re.compile(r'^(CLIENT_ID=)".*"$', re.M), r'\1"' + TXT + '"'),
        (re.compile(r'^(CLIENT_SECRET=)".*"$', re.M), r'\1"' + TXT + '"'),
    ],
    "credenciales.txt": [
        (re.compile(r'^(Client ID:\s*).*$', re.M), r'\1' + TXT),
        (re.compile(r'^(Client Secret:\s*).*$', re.M), r'\1' + TXT),
    ],
}
tocados = []
for dp, dn, fn in os.walk(root):
    dn[:] = [d for d in dn if d not in ('.git', '__pycache__')]
    for f in fn:
        regs = reglas.get(f)
        if not regs:
            continue
        p = os.path.join(dp, f)
        try:
            txt = open(p, encoding='utf-8').read()
        except (UnicodeDecodeError, OSError):
            continue
        nuevo = txt
        for rx, rep in regs:
            nuevo = rx.sub(rep, nuevo)
        if nuevo != txt:
            open(p, 'w', encoding='utf-8').write(nuevo)
            tocados.append(os.path.relpath(p, root))
if tocados:
    for t in tocados:
        print(f"   🔐 credenciales redactadas: {t}")
else:
    print("   ✅ copia publicada sin credenciales que redactar")
PY
    }
    sanear_dotfiles "${DOTFILES_HERMES}"

    # Verificación: la copia de dotfiles NO debe contener ninguna clave.
    # Se excluye backup-hermes.sh: lleva el patrón literal del escáner y se detectaba a sí mismo.
    if grep -rIlP --exclude='*.md' --exclude='backup-hermes.sh*' \
         '(GOCSPX-|AIza[0-9A-Za-z_-]{30,}|apps\.googleusercontent\.com|MIIE[A-Za-z0-9+/=]{40,}|(nvapi-|oc_sk_)[A-Za-z0-9_-]{15,}|(^|[^A-Za-z0-9])sk-[A-Za-z0-9]{25,}|AEMET_API_KEY=[A-Za-z0-9]{15,}|NVIDIA_API_KEY=[A-Za-z0-9_-]{15,}|OPENCODE_GO_API_KEY=[A-Za-z0-9_-]{15,})' \
         "${DOTFILES_HERMES}" 2>/dev/null | grep -q .; then
        echo "   ⚠️  ATENCIÓN: posibles claves en la copia de dotfiles. Revisar antes de commitear."
    else
        echo "   ✅ Copia en dotfiles libre de claves de API"
    fi
fi

# ─── 14. VERIFICACIÓN DURA del tarball contra la configuración VIVA ───
# No basta con que el tarball exista: se comprueba que lo que lleva dentro es
# exactamente lo que hay ahora en ~/.hermes y en ~/Config/hermes.
echo ""
echo "🔎 Verificando el tarball contra la configuración viva..."
TARBALL="${BACKUP_DIR}/${NAME}.tar.gz"
VERR=0
v_ok()   { echo "   ✅ $*"; }
v_fail() { echo "   ❌ $*"; VERR=$((VERR+1)); }

if [ -s "$TARBALL" ]; then v_ok "tarball creado"; else v_fail "el tarball no existe o está vacío"; fi
PERM_TAR="$(stat -c '%a' "$TARBALL" 2>/dev/null || echo '?')"
if [ "$PERM_TAR" = "600" ]; then v_ok "permisos 600"; else v_fail "permisos del tarball: ${PERM_TAR} (deben ser 600)"; fi
BYTES="$(stat -c '%s' "$TARBALL" 2>/dev/null || echo 0)"
if [ "${BYTES:-0}" -gt 1000000 ]; then v_ok "tamaño $(du -h "$TARBALL" | cut -f1)"; else v_fail "tarball sospechosamente pequeño (${BYTES} bytes)"; fi
ENTRADAS="$(tar -tzf "$TARBALL" 2>/dev/null | wc -l)" || ENTRADAS=0
if [ "$ENTRADAS" -gt 100 ]; then v_ok "${ENTRADAS} entradas"; else v_fail "solo ${ENTRADAS} entradas en el tarball"; fi

# Lo de dentro, byte a byte igual a lo vivo (config.yaml y el manual del esquema)
igual_dentro() { # $1 = ruta dentro del tar · $2 = fichero vivo · $3 = etiqueta
    if [ ! -f "$2" ]; then v_fail "$3: no existe el original ($2)"; return 0; fi
    local vivo dentro
    vivo="$(sha256sum "$2" | cut -d' ' -f1)"
    dentro="$( tar -xzOf "$TARBALL" "$1" 2>/dev/null | sha256sum | cut -d' ' -f1 )" || dentro=""
    if [ -n "$dentro" ] && [ "$vivo" = "$dentro" ]; then
        v_ok "$3 idéntico al vivo"
    else
        v_fail "$3 del tarball NO coincide con el vivo (o falta dentro)"
    fi
}
igual_dentro './config.yaml'        "${HERMES_ACTIVO}/config.yaml" 'config.yaml'
igual_dentro './esquema/AGENTS.md'  "${BACKUP_BASE}/AGENTS.md"     'AGENTS.md (manual del esquema)'

# Credenciales dentro del tarball, siempre 600
for c in .env auth.json; do
    LINEA="$(tar -tzvf "$TARBALL" 2>/dev/null | grep -E "credenciales/${c}$" | head -1 || true)"
    case "$LINEA" in
        -rw-------*) v_ok "credenciales/${c} (600)" ;;
        "")          v_fail "falta credenciales/${c} en el tarball" ;;
        *)           v_fail "credenciales/${c} con permisos ${LINEA%% *} (deben ser 600)" ;;
    esac
done

# Los perfiles secundarios NO viajan (nvidia, strata-local…): se reconstruyen aparte
if tar -tzf "$TARBALL" 2>/dev/null | grep -q '^\./profiles/'; then
    v_fail "el tarball incluye profiles/ (perfiles secundarios)"
else
    v_ok "sin perfiles secundarios"
fi

# Respaldo canónico (sesion-hermes) al día con lo vivo
if [ -f "${SESION_DIR}/config.yaml" ] && cmp -s "${SESION_DIR}/config.yaml" "${HERMES_ACTIVO}/config.yaml"; then
    v_ok "sesion-hermes/config.yaml igual al vivo"
else
    v_fail "sesion-hermes/config.yaml NO coincide con ${HERMES_ACTIVO}/config.yaml"
fi

# La copia de dotfiles no puede llevar claves de API (se commitea a git).
# backup-hermes.sh se excluye: contiene el patrón del escáner y se detectaba a sí mismo.
if [ -d "${DOTFILES_HERMES}" ] && grep -rIlP --exclude='*.md' --exclude='backup-hermes.sh*' \
     '(GOCSPX-|AIza[0-9A-Za-z_-]{30,}|apps\.googleusercontent\.com|MIIE[A-Za-z0-9+/=]{40,}|(nvapi-|oc_sk_)[A-Za-z0-9_-]{15,}|(^|[^A-Za-z0-9])sk-[A-Za-z0-9]{25,}|AEMET_API_KEY=[A-Za-z0-9]{15,}|NVIDIA_API_KEY=[A-Za-z0-9_-]{15,}|OPENCODE_GO_API_KEY=[A-Za-z0-9_-]{15,})' \
     "${DOTFILES_HERMES}" 2>/dev/null | grep -q .; then
    v_fail "hay posibles claves de API en ${DOTFILES_HERMES/#$HOME/~} (no commitear)"
else
    v_ok "copia de dotfiles libre de claves"
fi

# ─── 15. AUDITORÍA (sin el vault): manual ↔ configuración viva ↔ copias ───
# Va ANTES del espejo a propósito (13/12/2026): el vault es derivado y no debe
# publicar nada que no haya pasado el control. Se salta el vault porque todavía no
# se ha refrescado; la §17 lo comprueba después. Corregir el canónico y repetir.
echo ""
echo "🧭 Auditando la documentación contra la configuración viva (sin el vault)..."
AUDIT_OK=0
if [ -f "${BACKUP_BASE}/hermes-auditoria-manual.sh" ]; then
    if SALIDA_AUDIT="$(bash "${BACKUP_BASE}/hermes-auditoria-manual.sh" --sin-espejo 2>&1)"; then
        if echo "$SALIDA_AUDIT" | grep -q 'SIN DESFASES'; then
            AUDIT_OK=1
            echo "$SALIDA_AUDIT" | grep -E 'SIN DESFASES' | tail -1 | sed 's/^/   /'
        else
            echo "$SALIDA_AUDIT" | tail -10 | sed 's/^/   /'
            echo "   ❌ la auditoría no confirmó «SIN DESFASES»"
        fi
    else
        echo "$SALIDA_AUDIT" | tail -15 | sed 's/^/   /'
        echo "   ❌ la documentación NO refleja la configuración viva (corrige AGENTS.md y repite)"
    fi
else
    echo "   ❌ falta hermes-auditoria-manual.sh en ${BACKUP_BASE}"
fi

# ─── 16. ESPEJO EN EL VAULT DE OBSIDIAN (solo con la auditoría en verde) ───
# La documentación vive espejada en el vault: si no se refresca queda una versión
# vieja a la vista de Antonio, y si se refresca sin validar se publica lo no revisado.
echo ""
if [ "${AUDIT_OK}" -eq 1 ]; then
    echo ""
    echo "🪞 Actualizando el espejo del vault de Obsidian..."
    ESPEJO_OK=0
    if [ -f "${BACKUP_BASE}/espejo-vault.sh" ]; then
        if SALIDA_ESPEJO="$(bash "${BACKUP_BASE}/espejo-vault.sh" 2>&1)"; then
            if echo "$SALIDA_ESPEJO" | grep -q 'el vault no existe'; then
                echo "   ❌ el vault de Obsidian no está disponible (¿MEGA sin montar?)"
            elif echo "$SALIDA_ESPEJO" | grep -q 'fin:'; then
                ESPEJO_OK=1
                echo "$SALIDA_ESPEJO" | grep -E 'fin:|actualiz' | tail -2 | sed 's/^/   /'
                echo "   ✅ espejo al día"
            else
                echo "$SALIDA_ESPEJO" | tail -5 | sed 's/^/   /'
                echo "   ❌ el espejo no informó de ninguna pasada (no se puede dar por bueno)"
            fi
        else
            echo "$SALIDA_ESPEJO" | tail -5 | sed 's/^/   /'
            echo "   ❌ el espejo falló (¿vault de MEGA sin montar?)"
        fi
    else
        echo "   ❌ falta espejo-vault.sh en ${BACKUP_BASE}"
    fi

else
    echo "⏭️  Espejo NO refrescado: la auditoría ha detectado desfases."
    echo "   Se corrige el canónico, se repite el backup y solo entonces se espeja."
    ESPEJO_OK=0
fi

# ─── 17. AUDITORÍA FINAL, ya con el vault refrescado ───
# La de la §15 va sin el vault (no puede compararlo antes de escribirlo); esta comprueba
# que el espejo que acaba de publicarse es fiel al origen. Solo entonces hay verde.
echo ""
echo "🔎 Confirmando que el espejo publicado es fiel al origen..."
AUDIT2_OK=0
if SALIDA_AUDIT2="$(bash "${BACKUP_BASE}/hermes-auditoria-manual.sh" 2>&1)"; then
    if echo "$SALIDA_AUDIT2" | grep -q 'SIN DESFASES'; then
        AUDIT2_OK=1
        echo "$SALIDA_AUDIT2" | grep -E 'SIN DESFASES' | tail -1 | sed 's/^/   /'
    else
        echo "$SALIDA_AUDIT2" | tail -10 | sed 's/^/   /'
        echo "   ❌ la auditoría final no confirmó «SIN DESFASES»"
    fi
else
    echo "$SALIDA_AUDIT2" | tail -15 | sed 's/^/   /'
    echo "   ❌ tras espejar, la documentación y el vault siguen sin cuadrar"
fi

# ─── 18. Veredicto: el backup solo está BIEN si todo lo anterior está BIEN ───
echo ""
if [ "$VERR" -ne 0 ]; then
    echo "❌❌❌ BACKUP NO CONFORME: ${VERR} fallo(s) en la verificación del tarball. ❌❌❌"
    exit 6
fi
if [ "$AUDIT_OK" -ne 1 ] || [ "$AUDIT2_OK" -ne 1 ]; then
    echo "❌❌❌ BACKUP HECHO, PERO LA DOCUMENTACIÓN NO REFLEJA LA CONFIG VIVA. ❌❌❌"
    exit 4
fi
if [ "$ESPEJO_OK" -ne 1 ]; then
    echo "❌❌❌ BACKUP HECHO, PERO EL ESPEJO DE OBSIDIAN NO ESTÁ AL DÍA. ❌❌❌"
    exit 5
fi
echo "╔══════════════════════════════════════════════════════════════╗"
echo "║  ✅ RESPALDO COMPLETO Y COHERENTE                            ║"
echo "╚══════════════════════════════════════════════════════════════╝"
echo "   ✅ tarball verificado contra la config viva (sha256, 600, sin perfiles)"
echo "   ✅ respaldo canónico sesion-hermes/ y documentos/ al día"
echo "   ✅ copia saneada sin claves en ~/Documentos/dotfiles/hermes/"
echo "   ✅ espejo de Obsidian al día"
echo "   ✅ auditoría sin desfases"
exit 0
