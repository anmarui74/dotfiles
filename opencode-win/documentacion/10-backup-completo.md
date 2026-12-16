# 💾 Backup completo de OpenCode (Windows)

Orquestador `backup-completo.ps1`: backup completo, verificado y auditado en un solo comando.

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Activo | 17/11/2026 · rev. 17/11/2026 | Antonio |

> Port a PowerShell 5.1 de `~/Config/opencode/backup-completo.sh` (Linux): mismo orden de pasos, mismo
> comportamiento ante fallos (aborta), mismo contrato de códigos de salida y log persistente.

---

## 📑 Índice
1. [Qué hace](#qué-hace)
2. [Uso y parámetros](#uso-y-parámetros)
3. [Pasos que ejecuta](#pasos-que-ejecuta)
4. [Log, lock y códigos de salida](#log-lock-y-códigos-de-salida)
5. [Auditoría final](#auditoría-final)
6. [Tarea programada](#tarea-programada)
7. [Diferencias con Linux](#diferencias-con-linux)

---

## Qué hace

Encadena en un solo comando **todo** el proceso de copia de seguridad, abortando en cuanto un paso
falla (nada de backups a medias silenciosos):

| Qué | Dónde |
|-----|-------|
| Script | `D:\Linux\Config\opencode-win\scripts\backup-completo.ps1` (copia activa en `~\.config\opencode\scripts\`) |
| Config activa | `C:\Users\anmarui74\.config\opencode\` |
| Respaldo | `D:\Linux\Config\opencode-win\` |
| Dotfiles saneados | `D:\Linux\Documentos\dotfiles\opencode-win\` |
| Espejo partición Linux | `F:\@home\antonio\Config\opencode-win` · `F:\@home\antonio\Documentos\dotfiles\opencode-win` |
| Log | `C:\Users\anmarui74\.config\opencode\data\backup-completo.log` |
| Lock | `C:\Users\anmarui74\.config\opencode\data\backup-completo.lock` |

El copiado de ficheros lo sigue haciendo `backup-opencode.ps1`; este orquestador añade las
verificaciones, la comparación hash, la comprobación del vault de Obsidian y la auditoría final.

---

## Uso y parámetros

```powershell
# Backup completo (avisa si un manual está desfasado)
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\backup-completo.ps1

# Aborta si algún manual está desfasado
powershell -ExecutionPolicy Bypass -File D:\Linux\Config\opencode-win\scripts\backup-completo.ps1 -EstrictoDocumentacion

# Omitir comprobaciones
... -SinDocs        # no verifica los manuales
... -SinEspejo      # no comprueba el vault de Obsidian
... -SinF           # no publica el espejo en F:

# Otros
... -RetentionDays 60
... -Ayuda
```

| Parámetro | Efecto |
|-----------|--------|
| `-BackupRoot` | Raíz del respaldo (por defecto `D:\Linux\Config\opencode-win`) |
| `-ConfigRoot` | Config activa (por defecto `%USERPROFILE%\.config\opencode`) |
| `-RetentionDays` | Días de retención de las copias del grafo (30 por defecto) |
| `-SinDocs` | Omite la verificación de los manuales |
| `-EstrictoDocumentacion` | Aborta si un manual está desfasado |
| `-SinEspejo` | Omite la comprobación del vault de Obsidian |
| `-SinF` | No publica el espejo en `F:` |

---

## Pasos que ejecuta

| # | Paso | Detalle | Script |
|---|------|---------|--------|
| 1 | Verificación del setup | Sintaxis del instalador, `PSScriptAnalyzer`, estructura, cobertura de ficheros activos, scripts y comandos | `check-setup-completo.ps1` |
| 2 | Verificación de los manuales | Cadenas fijas (modelos, agentes, whitelist, MCPs, LSP, versión y dependencias) + **auditoría profunda** (versiones de herramientas, todos los modelos NVIDIA, límites, compactación y estado de las tareas) contra la config real | `check-documentacion.ps1` + `auditar-configuracion.ps1` |
| 3 | Copia real | Grafo de memoria (con fecha + copia viva), `auth.json`, retención, sync de la config, Obsidian, dotfiles y `F:` | `backup-opencode.ps1 -SinDocs` |
| 4 | Comparación hash | SHA256 activo == respaldo fichero a fichero | `check-setup-completo.ps1 -CompararActivo` |
| 5 | Espejo de Obsidian | Bloqueante: cualquier desfase aborta (si el vault no existe, avisa) | `sync-obsidian.ps1 -Check` |
| 6 | Auditoría final | Estructura, secretos, grafo, credenciales y tarea programada | interna |

---

## Log, lock y códigos de salida

- **Log:** cada línea lleva `dd/mm/yyyy HH:mm:ss` en `data\backup-completo.log`.
- **Lock:** evita dos ejecuciones simultáneas; si el PID del lock sigue vivo, la segunda sale con 1.
- **Códigos:** `0` = correcto · `1` = abortado · `2` = terminado con avisos (revisar el log).

```text
17/11/2026 16:24:51 🟢🟢🟢 BACKUP COMPLETO CORRECTO: setup · manuales · sync · hash · espejo · auditoria · dotfiles
```

---

## Auditoría final

| Comprobación | Resultado si falla |
|--------------|--------------------|
| Configs sueltos en la raíz del respaldo (`opencode*.json`, `cli.json`) | ❌ aborta |
| Espejos `AGENTS.md` y `README.md` en la raíz | ❌ aborta |
| `auth.json` en la raíz del respaldo (credenciales NVIDIA / OpenCode GO) | ❌ aborta |
| `.env` en `config\` del respaldo | 🟡 aviso |
| Claves API en dotfiles (`nvapi-*`, `sk-*`, `AEMET_API_KEY=`) | ❌ aborta |
| Ficheros/carpetas sensibles en dotfiles (`.env`, `auth.json`, `service.json`, `credenciales\`, `backups\`) | ❌ aborta |
| Grafo de memoria en activo y respaldo | ❌ aborta |
| Una sola copia del grafo en dotfiles | ❌ aborta |
| Tarea `OpenCode-Backup` apuntando a `backup-completo.ps1` | 🟡 aviso |
| Log de verificación de manuales presente | 🟡 aviso |

---

## Tarea programada

La tarea `OpenCode-Backup` ejecuta este orquestador a diario:

```powershell
Get-ScheduledTaskInfo -TaskName "OpenCode-Backup"     # última ejecución y resultado
Start-ScheduledTask    -TaskName "OpenCode-Backup"    # lanzarlo ahora
```

El instalador (`instalar-opencode-win.ps1 -WithTasks`) la registra apuntando a `backup-completo.ps1`
y, si no existe, usa `backup-opencode.ps1` como respaldo. Se configura con
`-StartWhenAvailable` y se permite ejecutar con batería.

Desde el 13/12/2026 la tarea ejecuta el orquestador con **`-EstrictoDocumentacion`**: si los manuales
(o la auditoría profunda) detectan un desfase, el backup **aborta con código 1** en vez de terminar
con avisos. Es el comportamiento buscado: primero se corrige la documentación y luego se copia.

---

## Diferencias con Linux

| Aspecto | Linux (`backup-completo.sh`) | Windows (`backup-completo.ps1`) |
|---------|------------------------------|---------------------------------|
| Refresco de kernel | Paso 0 (hardware-info.md + índice + heredoc) | No aplica (no hay `uname` ni índice de hardware) |
| Tarball de backup | `opencode-backup-*.tar.gz` con `restore.sh` | No hay tarballs: el respaldo es la carpeta `opencode-win\` |
| Lock | `/tmp/opencode-backup-completo.lock` | `data\backup-completo.lock` (PID real) |
| Log | `$ACTIVO/data/backup-completo.log` | Igual ruta, mismo formato |
| Auditoría | Incluye permisos 600/700 y contenido del tarball | Incluye `auth.json`, dotfiles y tarea programada |
| api-keys | `~/Documentos/api-keys-opencode.md` | No aplica |

> 📁 `D:\Linux\Config\opencode-win\scripts\backup-completo.ps1` · `backup-opencode.ps1` · `check-setup-completo.ps1` · `check-documentacion.ps1` · `sync-obsidian.ps1`
