#!/bin/bash
# Backup de OpenCode - Script oficial según AGENTS.md
# Genera tarball con restore.sh actualizado
# Puntos de AGENTS.md líneas 59-68:
#   - Copia desde .config/opencode/ a Config/opencode/
#   - Actualiza backup-opencode.sh y bootstrap-ocv.sh
#   - restore.sh va dentro del tarball (lo genera este script)

# Uso: bash backup-opencode.sh            (backup manual CON verificación del setup)
#      bash backup-opencode.sh --simple   (backup simple SIN verificación: lo usa el
#                                          sync automático cada 30 min y backup-completo,
#                                          que ya verifican antes)
#      bash backup-opencode.sh --help

set -euo pipefail

MODO_SIMPLE=0
for a in "$@"; do
    case "$a" in
        --simple) MODO_SIMPLE=1 ;;
        -h|--help)
            sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *)
            echo "❌ Opción desconocida: $a (usa --help)" >&2
            exit 1 ;;
    esac
done

CONFIG_ACTIVO="/home/antonio/.config/opencode"
CONFIG_BACKUP="/home/antonio/Config/opencode"
BACKUP_DIR="${CONFIG_BACKUP}/backups/opencode"
DATE=$(date +%Y%m%d-%H%M%S)
BACKUP_NAME="opencode-backup-${DATE}"

BACKUP_ROOT="${BACKUP_DIR}/${BACKUP_NAME}"

echo "=== Backup OpenCode - $(date '+%d/%m/%Y %H:%M') ==="

# ─── 0. Verificación del setup ───
# El backup manual directo verifica antes de empaquetar. El automático (cada 30 min)
# y backup-completo pasan --simple porque YA han verificado (o porque el objetivo es
# no perder datos aunque el setup esté a medio editar; el completo lo pondrá al día).
if [ "$MODO_SIMPLE" = 1 ]; then
    echo "⏭️  Backup simple: verificación del setup omitida (la hace backup-completo.sh)"
elif [ -f "$HOME/.config/opencode/check-setup-completo.sh" ]; then
    echo "🔍 Verificando setup-opencode-completo.sh (check-setup-completo.sh)..."
    if bash "$HOME/.config/opencode/check-setup-completo.sh"; then
        echo "✅ Setup verificado correctamente. Continuando backup..."
    else
        echo ""
        echo "❌❌❌ VERIFICACIÓN DEL SETUP FALLIDA ❌❌❌"
        echo "   El setup-opencode-completo.sh no está correcto/completo."
        echo "   Corrige el setup ANTES de hacer el backup (ver AGENTS.md)."
        echo "   El backup se ABORTA para no guardar un setup defectuoso."
        echo "   Para un backup simple sin verificación: --simple"
        exit 1
    fi
else
    echo "⚠️ check-setup-completo.sh no encontrado. ¿Se instaló correctamente?"
fi

mkdir -p "${BACKUP_DIR}" "${BACKUP_ROOT}"
chmod 700 "${BACKUP_DIR}" 2>/dev/null || true

# ─── 1. Copiar estructura de .config/opencode/ excluyendo runtime y backups viejos
echo "📦 Copiando configuración desde ~/.config/opencode/..."
rsync -ah --delete \
  --exclude='backups/' \
  --exclude='sesion-opencode/' \
  --exclude='node_modules/' \
  --exclude='__pycache__/' \
  --exclude='*.pyc' \
  --exclude='data/memory/' \
  --exclude='data/*.log' \
  --exclude='data/dmi/' \
  --exclude='models/' \
  --exclude='build/' \
  --exclude='.git/' \
  --exclude='package-lock.json' \
  --exclude='package.json' \
  --exclude='*.tar.gz' \
  --exclude='opencode-backup-*/' \
  --exclude='opencode-sync-*.tar.gz' \
  --exclude='setup-opencode-completo.sh' \
  "${CONFIG_ACTIVO}/." "${BACKUP_ROOT}/"

# ─── 1b. Incluir respaldo OnlyOffice-IA en el tarball ───
if [ -d "${CONFIG_BACKUP}/data/onlyoffice-ai" ]; then
    mkdir -p "${BACKUP_ROOT}/data"
    # Ojo: `cp -r src dst` anida src dentro de dst si dst ya existe (creaba
    # data/onlyoffice-ai/onlyoffice-ai/). Borramos el destino primero.
    rm -rf "${BACKUP_ROOT}/data/onlyoffice-ai"
    cp -r "${CONFIG_BACKUP}/data/onlyoffice-ai" "${BACKUP_ROOT}/data/onlyoffice-ai"
    echo "   ✅ Respaldo OnlyOffice-IA incluido en el backup"
fi

# ─── 1b2. Incluir respaldo Dropbox (config oficial + CLI) en el tarball ───
if [ -d "${CONFIG_BACKUP}/data/dropbox" ]; then
    mkdir -p "${BACKUP_ROOT}/data"
    cp -r "${CONFIG_BACKUP}/data/dropbox" "${BACKUP_ROOT}/data/dropbox"
    echo "   ✅ Respaldo Dropbox incluido en el backup"
fi

# ─── 1b3. Incluir grafo de memoria (MCP memory) en el tarball ───
MEMORY_ACTIVO="${CONFIG_ACTIVO}/data/memory/memory.jsonl"
if [ -f "$MEMORY_ACTIVO" ]; then
    mkdir -p "${BACKUP_ROOT}/data/memory"
    cp "$MEMORY_ACTIVO" "${BACKUP_ROOT}/data/memory/memory.jsonl"
    echo "   ✅ Grafo de memoria (MCP memory) incluido en el backup"
    # Copia ESTABLE en Config/opencode/data/memory/ → es la que viaja a dotfiles,
    # en UNA sola copia (igual que hace MiMoCode con config/data/memory/).
    mkdir -p "${CONFIG_BACKUP}/data/memory"
    cp "$MEMORY_ACTIVO" "${CONFIG_BACKUP}/data/memory/memory.jsonl"
    # Copia fechada en ~/Config/opencode/backups/ → histórico LOCAL de rotación,
    # NO se copia a dotfiles (evitaba 179 ficheros duplicados en el repo).
    mkdir -p "${CONFIG_BACKUP}/backups"
    MEMORY_BACKUP_DATE=$(date +%Y%m%d-%H%M%S)
    cp "$MEMORY_ACTIVO" "${CONFIG_BACKUP}/backups/mcp-memory-backup-${MEMORY_BACKUP_DATE}.jsonl"
    echo "   ✅ Grafo en Config/opencode/data/memory/ (dotfiles) + copia fechada local"
fi

# ─── 1c. Incluir auth.json (claves de proveedores NVIDIA/OpenCode GO) ───
AUTH_JSON="/home/antonio/.local/share/opencode/auth.json"
if [ -f "$AUTH_JSON" ]; then
    mkdir -p "${BACKUP_ROOT}/credenciales"
    cp "$AUTH_JSON" "${BACKUP_ROOT}/credenciales/auth.json"
    echo "   ✅ auth.json incluido en el backup (credenciales de proveedores)"
else
    echo "   ⚠️ auth.json no encontrado en $AUTH_JSON"
fi

# ─── 1d. Incluir el listado de API keys de ~/Documentos ───
# Vive fuera de la config, así que sin esto se perdería al reinstalar.
# Va en credenciales/, que queda excluido de la copia en dotfiles.
APIKEYS_DOC="/home/antonio/Documentos/api-keys-opencode.md"
if [ -f "$APIKEYS_DOC" ]; then
    mkdir -p "${BACKUP_ROOT}/credenciales"
    cp "$APIKEYS_DOC" "${BACKUP_ROOT}/credenciales/api-keys-opencode.md"
    chmod 600 "${BACKUP_ROOT}/credenciales/api-keys-opencode.md"
    echo "   ✅ api-keys-opencode.md incluido en el backup (credenciales/)"

    # ─── 1d-bis. ¿El listado está al día? ───
    # Compara auth.json y .env con el markdown: si una clave vigente no aparece
    # en él, el listado se ha quedado atrás y hay que actualizarlo.
    DESFASE=$(python3 - "$AUTH_JSON" "$APIKEYS_DOC" "${CONFIG_ACTIVO}/.env" <<'PYCHK'
import json, re, sys

auth_file, doc_file, env_file = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    doc = open(doc_file, encoding="utf-8").read()
except OSError:
    sys.exit(0)

claves = []          # (origen, valor)
try:
    with open(auth_file, encoding="utf-8") as fh:
        for proveedor, datos in json.load(fh).items():
            clave = (datos or {}).get("key", "")
            if isinstance(clave, str) and len(clave) >= 20:
                claves.append((f"auth.json:{proveedor}", clave))
except (OSError, ValueError):
    pass
try:
    with open(env_file, encoding="utf-8") as fh:
        for linea in fh:
            m = re.match(r"^([A-Z0-9_]*(?:KEY|TOKEN|SECRET|PASSWORD))=(.+)$", linea.strip())
            if m and len(m.group(2)) >= 20 and not m.group(2).startswith("TU_CLAVE"):
                claves.append((f".env:{m.group(1)}", m.group(2)))
except OSError:
    pass

faltan = [origen for origen, clave in claves if clave not in doc]
if faltan:
    print(", ".join(faltan))
PYCHK
    )
    if [ -n "$DESFASE" ]; then
        echo "   ⚠️  api-keys-opencode.md DESACTUALIZADO: no incluye $DESFASE"
        echo "      Actualízalo en ~/Documentos/api-keys-opencode.md antes de dar el backup por bueno."
    else
        echo "   ✅ api-keys-opencode.md al día con auth.json y .env"
    fi
else
    echo "   ⚠️ api-keys-opencode.md no encontrado en $APIKEYS_DOC"
fi

# ─── 2. Generar restore.sh dentro del backup
echo "🔧 Creando restore.sh..."
cat > "${BACKUP_ROOT}/${BACKUP_NAME}-restore.sh" << 'RESTORE_EOF'
#!/bin/bash
# Restaurar OpenCode desde backup - generado automáticamente por backup-opencode.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_DIR="${SCRIPT_DIR}"
DEST_CONFIG="/home/antonio/.config/opencode"

echo "=== Restaurando OpenCode ==="
echo "Fuente: $SOURCE_DIR"
echo "Destino: ${DEST_CONFIG}"
echo ""

if [ ! -d "$SOURCE_DIR" ]; then
    echo "❌ ERROR: Directorio de backup no encontrado: $SOURCE_DIR"
    exit 1
fi

# Crear directorio destino si no existe
mkdir -p "$DEST_CONFIG"

# Copiar archivos (excluyendo el propio restore.sh y el setup completo)
echo "Copiando archivos..."
rsync -ah --exclude='*-restore.sh' \
       --exclude='setup-opencode-completo.sh' \
       "$SOURCE_DIR/" "${DEST_CONFIG}/."

# Restaurar respaldo OnlyOffice-IA en Config/opencode/data/
if [ -d "${SOURCE_DIR}/data/onlyoffice-ai" ]; then
    mkdir -p "/home/antonio/Config/opencode/data"
    cp -r "${SOURCE_DIR}/data/onlyoffice-ai" "/home/antonio/Config/opencode/data/onlyoffice-ai"
    echo "✅ Respaldo OnlyOffice-IA restaurado en Config/opencode/data/"
fi

# Restaurar respaldo Dropbox en Config/opencode/data/
if [ -d "${SOURCE_DIR}/data/dropbox" ]; then
    mkdir -p "/home/antonio/Config/opencode/data"
    cp -r "${SOURCE_DIR}/data/dropbox" "/home/antonio/Config/opencode/data/dropbox"
    echo "✅ Respaldo Dropbox restaurado en Config/opencode/data/"
fi

# Restaurar grafo de memoria (MCP memory) a su ubicación activa
if [ -f "${SOURCE_DIR}/data/memory/memory.jsonl" ]; then
    mkdir -p "/home/antonio/.config/opencode/data/memory"
    cp "${SOURCE_DIR}/data/memory/memory.jsonl" \
       "/home/antonio/.config/opencode/data/memory/memory.jsonl"
    echo "✅ Grafo de memoria (MCP memory) restaurado en .config/opencode/data/memory/"
fi

# El setup-opencode-completo.sh vive solo en la copia de seguridad
if [ -f "$SOURCE_DIR/setup-opencode-completo.sh" ]; then
    mkdir -p "/home/antonio/Config/opencode/sesion-opencode"
    cp "$SOURCE_DIR/setup-opencode-completo.sh" \
       "/home/antonio/Config/opencode/sesion-opencode/setup-opencode-completo.sh"
    echo "✅ setup-opencode-completo.sh restaurado en Config/opencode/sesion-opencode/"
fi

# Restaurar auth.json (credenciales de proveedores) a su ubicación original
if [ -f "${SOURCE_DIR}/credenciales/auth.json" ]; then
    mkdir -p "/home/antonio/.local/share/opencode"
    cp "${SOURCE_DIR}/credenciales/auth.json" \
       "/home/antonio/.local/share/opencode/auth.json"
    echo "✅ auth.json restaurado en .local/share/opencode/"
fi

# Restaurar el listado de API keys en ~/Documentos
if [ -f "${SOURCE_DIR}/credenciales/api-keys-opencode.md" ]; then
    mkdir -p "/home/antonio/Documentos"
    cp "${SOURCE_DIR}/credenciales/api-keys-opencode.md" \
       "/home/antonio/Documentos/api-keys-opencode.md"
    chmod 600 "/home/antonio/Documentos/api-keys-opencode.md"
    echo "✅ api-keys-opencode.md restaurado en ~/Documentos/"
fi

if [ $? -eq 0 ]; then
    echo ""
    echo "✅ Restauración completada en ${DEST_CONFIG}"

    # Verificar archivos críticos
    if [ -f "${DEST_CONFIG}/opencode.json" ] && \
       [ -f "${DEST_CONFIG}/AGENTS.md" ] && \
       [ -f "${DEST_CONFIG}/init-opencode.sh" ]; then
        echo "✅ Archivos principales verificados correctamente"

        # Inicializar si es necesario
        if [ -x "${DEST_CONFIG}/init-opencode.sh" ]; then
            echo ""
            echo "🚀 Ejecutando inicialización de OpenCode..."
            bash "${DEST_CONFIG}/init-opencode.sh"
        fi
    else
        echo "⚠️  Algunos archivos faltantes. Revisa la restauración:"
        ls -la "${DEST_CONFIG}" | head -20
    fi

    echo ""
    echo "✅ Backup restaurado correctamente"
else
    echo "❌ ERROR: Fallo al copiar archivos"
    exit 1
fi
RESTORE_EOF

chmod +x "${BACKUP_ROOT}/${BACKUP_NAME}-restore.sh"
echo "   ✅ restore.sh creado"

# ─── 3. Copiar scripts de instalación (si existen en Config)
echo ""
echo "📋 Verificando scripts de instalación..."

if [ -f "${CONFIG_BACKUP}/sesion-opencode/setup-opencode-completo.sh" ]; then
    cp "${CONFIG_BACKUP}/sesion-opencode/setup-opencode-completo.sh" \
       "${BACKUP_ROOT}/setup-opencode-completo.sh" && \
    echo "   ✅ setup-opencode-completo.sh copiado" || \
    echo "   ⚠️  setup-opencode-completo.sh no encontrado en Config/"
fi

if [ -f "${CONFIG_BACKUP}/sesion-opencode/bootstrap-ocv.sh" ]; then
    cp "${CONFIG_BACKUP}/sesion-opencode/bootstrap-ocv.sh" \
       "${BACKUP_ROOT}/bootstrap-ocv.sh" && \
    echo "   ✅ bootstrap-ocv.sh copiado" || \
    echo "   ⚠️  bootstrap-ocv.sh no encontrado en Config/"
fi

# ─── 4. Generar tarball del backup
echo ""
echo "📦 Creando tarball..."
cd "${BACKUP_ROOT}"
# Permisos 600: dentro va credenciales/auth.json con las claves en claro
( umask 077; tar -czf "${BACKUP_DIR}/${BACKUP_NAME}.tar.gz" . )
chmod 600 "${BACKUP_DIR}/${BACKUP_NAME}.tar.gz" 2>/dev/null || true
cd - > /dev/null

BACKUP_SIZE=$(ls -lh "${BACKUP_DIR}/${BACKUP_NAME}.tar.gz" | awk '{print $5}')
echo "   ✅ Tarball creado (${BACKUP_SIZE}): ${BACKUP_DIR}/${BACKUP_NAME}.tar.gz"

# ─── 5. Limpiar directorio temporal del backup
echo ""
echo "🧹 Limpiando directorio temporal..."
rm -rf "${BACKUP_ROOT}"

# ─── 5. Retención: borrar tarballs con más de 30 días (LOG_RETENTION_DAYS) ───
RETENTION_DAYS="${LOG_RETENTION_DAYS:-30}"
echo ""
echo "🧹 Aplicando retención (${RETENTION_DAYS} días) en ${BACKUP_DIR}..."
OLD_TARBALLS=$(find "${BACKUP_DIR}" -maxdepth 1 -name 'opencode-*.tar.gz' -mtime +"${RETENTION_DAYS}" 2>/dev/null | wc -l)
if [ "${OLD_TARBALLS}" -gt 0 ]; then
    find "${BACKUP_DIR}" -maxdepth 1 -name 'opencode-*.tar.gz' -mtime +"${RETENTION_DAYS}" -delete 2>/dev/null || true
    echo "   🗑️  ${OLD_TARBALLS} tarballs antiguos eliminados (más de ${RETENTION_DAYS} días)"
else
    echo "   ✅ No hay tarballs antiguos que eliminar"
fi

# Retención del grafo de memoria: borrar copias mcp-memory-backup-*.jsonl con más de 30 días
OLD_MEMORY=$(find "${CONFIG_BACKUP}/backups" -maxdepth 1 -name 'mcp-memory-backup-*.jsonl' -mtime +"${RETENTION_DAYS}" 2>/dev/null | wc -l)
if [ "${OLD_MEMORY}" -gt 0 ]; then
    find "${CONFIG_BACKUP}/backups" -maxdepth 1 -name 'mcp-memory-backup-*.jsonl' -mtime +"${RETENTION_DAYS}" -delete 2>/dev/null || true
    echo "   🗑️  ${OLD_MEMORY} copias del grafo de memoria antiguas eliminadas (más de ${RETENTION_DAYS} días)"
fi

# ─── 6. Poda diaria: conservar solo el ÚLTIMO tarball y la ÚLTIMA copia del grafo de cada día ───
echo "🗂️  Podando duplicados del mismo día (se conserva el último)..."
PODADOS=0
for f in "${BACKUP_DIR}"/opencode-*_*.tar.gz "${BACKUP_DIR}"/opencode-*-*.tar.gz; do
    [ -f "$f" ] || continue
    DAY=$(basename "$f" | grep -oE '[0-9]{8}' | head -1 || true)
    [ -n "$DAY" ] || continue
    LAST=$(find "${BACKUP_DIR}" -maxdepth 1 -name "opencode-*-${DAY}-*.tar.gz" 2>/dev/null | sort | tail -1)
    if [ -n "$LAST" ] && [ "$f" != "$LAST" ]; then
        rm -f "$f"
        PODADOS=$((PODADOS+1))
    fi
done
echo "   🗑️  ${PODADOS} tarballs duplicados del mismo día eliminados"

PODADOS_MEMORIA=0
for f in "${CONFIG_BACKUP}/backups"/mcp-memory-backup-*.jsonl; do
    [ -f "$f" ] || continue
    DAY=$(basename "$f" | grep -oE '[0-9]{8}' | head -1 || true)
    [ -n "$DAY" ] || continue
    LAST=$(find "${CONFIG_BACKUP}/backups" -maxdepth 1 -name "mcp-memory-backup-${DAY}-*.jsonl" 2>/dev/null | sort | tail -1)
    if [ -n "$LAST" ] && [ "$f" != "$LAST" ]; then
        rm -f "$f"
        PODADOS_MEMORIA=$((PODADOS_MEMORIA+1))
    fi
done
echo "   🗑️  ${PODADOS_MEMORIA} copias del grafo duplicadas del mismo día eliminadas"

# ─── 7. Copia en dotfiles (SIN claves de API) ───
# Cada backup vuelca la copia canónica al repo de dotfiles EXCLUYENDO cualquier
# archivo con claves de API (tarballs, .env, auth.json, credenciales/) y sanea el
# instalador desde cero (que embebe el .env con la AEMET_API_KEY real).
DOTFILES_OPENCODE="${HOME}/Documentos/dotfiles/opencode"
if [ -d "${HOME}/Documentos/dotfiles" ]; then
    echo ""
    echo "🔐 Sincronizando copia en dotfiles (SIN claves de API)..."
    mkdir -p "${DOTFILES_OPENCODE}"
    rsync -a --delete --delete-excluded \
      --exclude='backups/' \
      --exclude='.env' --exclude='*.env' \
      --exclude='auth.json' \
      --exclude='service.json' \
      --exclude='credenciales/' \
      --exclude='*.tar.gz' \
      --exclude='node_modules/' \
      --exclude='__pycache__/' \
      --exclude='*.pyc' \
      --exclude='models/' \
      --exclude='build/' \
      --exclude='data/*.log' \
      --exclude='data/onlyoffice-ai/localstorage-snapshot/' \
      --exclude='mcp-memory-backup-*.jsonl' \
      --exclude='*.bak*' \
      "${CONFIG_BACKUP}/" "${DOTFILES_OPENCODE}/"

    # Eliminar cualquier resto con credenciales que pudiera haber quedado
    find "${DOTFILES_OPENCODE}" -name '*.tar.gz' -delete 2>/dev/null || true
    find "${DOTFILES_OPENCODE}" \( -name '.env' -o -name 'auth.json' -o -name 'service.json' \) -delete 2>/dev/null || true
    rm -rf "${DOTFILES_OPENCODE}/credenciales" 2>/dev/null || true
    # El snapshot de localStorage del plugin OnlyOffice-IA guarda la clave del proveedor
    # (localstorage-snapshot/leveldb/*.log): basura de caché, fuera del repo público.
    rm -rf "${DOTFILES_OPENCODE}/data/onlyoffice-ai/localstorage-snapshot" 2>/dev/null || true

    # Saneado del instalador desde cero (embebe el .env con claves reales).
    # Se cubren las variables conocidas y, de forma genérica, cualquier *_KEY,
    # *_TOKEN, *_SECRET o *_PASSWORD con valor largo (así no se repite el fallo
    # cuando se añade una clave nueva al .env).
    SETUP_DOTFILES="${DOTFILES_OPENCODE}/sesion-opencode/setup-opencode-completo.sh"
    if [ -f "$SETUP_DOTFILES" ]; then
        sed -E -i \
            -e 's/^(AEMET_API_KEY=).*/\1TU_CLAVE_AQUI/' \
            -e 's/^(OPENCODE_GO_ONLYOFFICE_KEY=).*/\1TU_CLAVE_AQUI/' \
            -e 's/^((export )?[A-Z0-9_]*(KEY|TOKEN|SECRET|PASSWORD)=)[A-Za-z0-9_.\-]{20,}$/\1TU_CLAVE_AQUI/' \
            "$SETUP_DOTFILES"
    fi

    # Verificación: la copia de dotfiles no debe contener claves
    if grep -rIlP --exclude='*.md' --exclude-dir=node_modules \
         '(nvapi-|oc_sk_)[A-Za-z0-9_-]{15,}|(^|[^A-Za-z0-9])sk-[A-Za-z0-9]{25,}|AEMET_API_KEY=[A-Za-z0-9]{15,}' \
         "${DOTFILES_OPENCODE}" 2>/dev/null | grep -q .; then
        echo "   ⚠️  ATENCIÓN: posibles claves en la copia de dotfiles. Revisar antes de commitear."
    else
        echo "   ✅ Copia en dotfiles libre de claves de API"
    fi

    # Verificación aparte para service.json (password del servicio local V2)
    if find "${DOTFILES_OPENCODE}" -name 'service.json*' 2>/dev/null | grep -q .; then
        echo "   ⚠️  ATENCIÓN: service.json encontrado en dotfiles (contiene password del servicio V2). Eliminar antes de commitear."
    else
        echo "   ✅ service.json ausente en dotfiles (correcto)"
    fi
fi

echo ""
echo "✅ Backup completado!"
echo ""
echo "Ubicación: ${BACKUP_DIR}/${BACKUP_NAME}.tar.gz"
echo "Para restaurar:"
echo "  1. tar -xzf ${CONFIG_BACKUP}/${BACKUP_NAME}.tar.gz -C /tmp/restore-opencode"
echo "  2. bash /tmp/restore-opencode/*-restore.sh"
echo ""
