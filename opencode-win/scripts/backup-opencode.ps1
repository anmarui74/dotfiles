<#
.SYNOPSIS
  Backup del grafo de memoria de OpenCode + sincronizacion de la config activa.

.DESCRIPTION
  Flujo completo de backup (un solo comando):
  0. Verifica el setup (instalador, estructura, scripts, comandos) -> aborta si falla.
  0b. Verifica que los manuales Markdown reflejen la configuracion real
      (check-documentacion.ps1).
  1. Copia el grafo de memoria (memory.jsonl) a data\memory\mcp-memory-backup-<fecha>.jsonl
     en D:\Linux\Config\opencode-win (retencion de 30 dias) y auth.json.
  2. Ejecuta sync-opencode.ps1 para sincronizar la config activa con el backup
     y espejar los manuales al vault de Obsidian (aplica + comprueba).
  2b. Verifica que el respaldo sea identico a la config activa (hash a hash).
  3. Vuelca la config saneada (sin claves) a los dotfiles.
  4. Publica un espejo en F: (particion Linux).
  Es idempotente y seguro: no borra nada salvo backups antiguos (retencion).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File backup-opencode.ps1

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File backup-opencode.ps1 -EstrictoDocumentacion
#>
[CmdletBinding()]
param(
  [string]$BackupRoot = "D:\Linux\Config\opencode-win",
  [int]$RetentionDays = 30,
  [string]$DestinoFConfig   = "F:\@home\antonio\Config\opencode-win",
  [string]$DestinoFDotfiles = "F:\@home\antonio\Documentos\dotfiles\opencode-win",
  [string]$UnidadF = "F:",
  [switch]$SinF,
  [switch]$SinDocs,
  [switch]$EstrictoDocumentacion
)

$ErrorActionPreference = "Continue"

$MemoryFile   = Join-Path $env:USERPROFILE ".config\opencode\data\memory\memory.jsonl"
$MemoryBackup = Join-Path $BackupRoot "data\memory"
$SyncScript   = Join-Path $BackupRoot "scripts\sync-opencode.ps1"
$CheckScript  = Join-Path $BackupRoot "scripts\check-setup-completo.ps1"
$DocScript    = Join-Path $BackupRoot "scripts\check-documentacion.ps1"

function Write-Step($msg, $color = "Cyan") { Write-Host $msg -ForegroundColor $color }
function Write-Ok($msg)  { Write-Host "🟢 $msg" -ForegroundColor Green }
function Write-Warn2($msg) { Write-Host "🟡 $msg" -ForegroundColor Yellow }

# Espejo fiel de carpetas (equivalente a robocopy /MIR): el destino queda idéntico
# al origen, borrando lo que sobre, salvo los nombres de $Keep. Omite siempre .git.
function Sync-Mirror {
  param(
    [Parameter(Mandatory=$true)][string]$Source,
    [Parameter(Mandatory=$true)][string]$Dest,
    [string[]]$Keep = @()
  )
  if (-not (Test-Path -LiteralPath $Source)) { Write-Warn2 "Origen no existe: $Source"; return }
  New-Item -ItemType Directory -Path $Dest -Force | Out-Null
  # Purga del destino salvo lo preservado
  Get-ChildItem -LiteralPath $Dest -Force -ErrorAction SilentlyContinue |
    Where-Object { $Keep -notcontains $_.Name } |
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
  # Copia del origen (siempre sin .git)
  Get-ChildItem -LiteralPath $Source -Recurse -Force -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch '\\\.git(\\|$)' } |
    ForEach-Object {
      $rel = $_.FullName.Substring($Source.Length).TrimStart('\')
      $dst = Join-Path $Dest $rel
      if ($_.PSIsContainer) {
        if (-not (Test-Path -LiteralPath $dst)) { New-Item -ItemType Directory -Path $dst -Force | Out-Null }
      } else {
        $dir = Split-Path $dst -Parent
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Copy-Item -LiteralPath $_.FullName -Destination $dst -Force
      }
    }
}

# --- 0) Verificacion previa (check-setup-completo.ps1) --------------------
if (Test-Path -LiteralPath $CheckScript) {
  Write-Step "Verificando el setup antes del backup..."
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $CheckScript -BackupRoot $BackupRoot
  if ($LASTEXITCODE -ne 0) {
    Write-Warn2 "check-setup-completo.ps1 devolvio errores -> BACKUP ABORTADO."
    exit 1
  }
} else {
  Write-Warn2 "No se encontro check-setup-completo.ps1 (se continua sin verificar)."
}

# --- 0b) Documentacion vs configuracion real ------------------------------
if ($SinDocs) {
  Write-Step "Verificacion de la documentacion omitida (-SinDocs)."
} elseif (Test-Path -LiteralPath $DocScript) {
  Write-Step "Verificando que los manuales reflejen la configuracion real..."
  $docArgs = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$DocScript`"", "-BackupRoot", "`"$BackupRoot`"")
  if ($EstrictoDocumentacion) { $docArgs += "-Estricto" }
  & powershell.exe @docArgs
  if ($LASTEXITCODE -ne 0) {
    if ($EstrictoDocumentacion) {
      Write-Warn2 "check-documentacion.ps1 detecto desfases -> BACKUP ABORTADO."
      exit 1
    }
    Write-Warn2 "Desfases de documentacion detectados (corregir antes de publicar; el backup continua)."
  }
} else {
  Write-Warn2 "No se encontro check-documentacion.ps1 (se continua sin verificar los manuales)."
}

# --- 1) Grafo de memoria --------------------------------------------------
New-Item -ItemType Directory -Path $MemoryBackup -Force | Out-Null

if (Test-Path -LiteralPath $MemoryFile) {
  $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
  $dest  = Join-Path $MemoryBackup ("mcp-memory-backup-{0}.jsonl" -f $stamp)
  Copy-Item -LiteralPath $MemoryFile -Destination $dest -Force
  Write-Ok "Grafo de memoria copiado: $dest"
  # Deduplicado global: si hay varias copias con el MISMO contenido (hash SHA256),
  # se conserva solo la mas reciente de cada contenido. Evita acumular copias
  # identicas del grafo en cada ejecucion del backup.
  try {
    $todos = Get-ChildItem -LiteralPath $MemoryBackup -Filter "mcp-memory-backup-*.jsonl" -ErrorAction SilentlyContinue
    $porHash = @{}
    foreach ($f in $todos) {
      $h = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
      if (-not $porHash.ContainsKey($h)) { $porHash[$h] = @() }
      $porHash[$h] += $f
    }
    foreach ($k in @($porHash.Keys)) {
      $grupo = @($porHash[$k] | Sort-Object Name -Descending)
      if ($grupo.Count -gt 1) {
        for ($i = 1; $i -lt $grupo.Count; $i++) {
          if ($grupo[$i].FullName -ne $dest) { Remove-Item -LiteralPath $grupo[$i].FullName -Force }
        }
      }
    }
  } catch { Write-Warn2 "No se pudo deduplicar el grafo de memoria: $($_.Exception.Message)" }
  # Copia viva del grafo (se restaura a la ruta activa al reinstalar)
  Copy-Item -LiteralPath $MemoryFile -Destination (Join-Path $MemoryBackup "memory.jsonl") -Force
  Write-Ok "Grafo actualizado: $(Join-Path $MemoryBackup 'memory.jsonl')"
} else {
  Write-Warn2 "No existe el grafo de memoria en $MemoryFile (aun no se ha usado OpenCode con el MCP memory)."
}

# --- 1b) Credenciales de proveedores (auth.json) --------------------------
# Sin este fichero los agentes en la nube (NVIDIA nvapi-*, OpenCode GO sk-*)
# no funcionan tras reinstalar. NO se copia a dotfiles (contiene claves).
$AuthSrc = Join-Path $env:USERPROFILE ".local\share\opencode\auth.json"
$AuthDst = Join-Path $BackupRoot "auth.json"
if (Test-Path -LiteralPath $AuthSrc) {
  Copy-Item -LiteralPath $AuthSrc -Destination $AuthDst -Force
  Write-Ok "Credenciales de proveedores copiadas: $AuthDst"
} else {
  Write-Warn2 "No existe $AuthSrc (sin credenciales de proveedores en el respaldo)."
}

# Retencion: por la FECHA DEL NOMBRE del backup (yyyyMMdd), no por LastWriteTime.
# Copy-Item conserva la fecha de modificacion del memory.jsonl original, asi que
# ningun backup parecia antiguo nunca y se acumulaban todos. Si el nombre no tiene
# fecha, se usa CreationTime como respaldo.
$cutoff = (Get-Date).AddDays(-$RetentionDays)
$old = Get-ChildItem -LiteralPath $MemoryBackup -Filter "mcp-memory-backup-*.jsonl" -ErrorAction SilentlyContinue |
       Where-Object {
         $dt = $null
         if ($_.Name -match '^mcp-memory-backup-(\d{8})-') {
           try { $dt = [datetime]::ParseExact($Matches[1], 'yyyyMMdd', $null) } catch { $dt = $null }
         }
         if ($null -eq $dt) { $dt = $_.CreationTime }
         $dt -lt $cutoff
       }
foreach ($f in $old) {
  Remove-Item -LiteralPath $f.FullName -Force
  Write-Warn2 "Backup antiguo eliminado (retencion): $($f.Name)"
}

# --- 2) Sincronizacion de la config ---------------------------------------
if (Test-Path -LiteralPath $SyncScript) {
  Write-Step "Sincronizando config activa con el backup..."
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $SyncScript
  if ($LASTEXITCODE -ne 0) {
    Write-Warn2 "sync-opencode.ps1 devolvio errores -> BACKUP ABORTADO."
    exit 1
  }
} else {
  Write-Warn2 "No se encontro sync-opencode.ps1 en $SyncScript"
}

# --- 2b) Verificacion post-sync: activo == respaldo -----------------------
if (Test-Path -LiteralPath $CheckScript) {
  Write-Step "Verificando que el respaldo sea identico a la config activa..."
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $CheckScript -BackupRoot $BackupRoot -CompararActivo
  if ($LASTEXITCODE -ne 0) {
    Write-Warn2 "El respaldo no coincide con la config activa -> BACKUP ABORTADO."
    exit 1
  }
} else {
  Write-Warn2 "No se encontro check-setup-completo.ps1 (sin verificacion post-sync)."
}

# --- 3) Copia saneada a dotfiles (espejo, sin claves API) ------------------
# Regenera la copia de dotfiles desde cero (espejo), preservando .git y
# .gitignore. Evita la acumulacion de residuos (equivale a rsync --delete).
$DotfilesRoot = "D:\Linux\Documentos\dotfiles\opencode-win"
$BackupConfig = Join-Path $BackupRoot "config"

function Test-BadPath([string]$full) {
  $name = Split-Path $full -Leaf
  if ($name -like '.env*' -or $name -eq 'auth.json' -or
      $name -like 'mcp-memory-backup-*.jsonl' -or $name -like '*.tar.gz' -or
      $name -like '*.bak*' -or $name -like '*.log' -or $name -like '*.pyc') { return $true }
  $parts = $full -split '\\'
  foreach ($d in @('credenciales', 'backups', 'node_modules', '__pycache__', 'venv')) {
    if ($parts -contains $d) { return $true }
  }
  return $false
}

if (Test-Path -LiteralPath $DotfilesRoot) {
  Write-Step "Purgando residuos de dotfiles (espejo)..."
  Get-ChildItem -LiteralPath $DotfilesRoot -Force |
    Where-Object { $_.Name -notin @('.git', '.gitignore') } |
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
} else {
  New-Item -ItemType Directory -Path $DotfilesRoot -Force | Out-Null
}

# Fuentes gestionadas -> destino (config va PLANO en la raiz de dotfiles)
$sources = [ordered]@{
  ""              = $BackupConfig
  "documentacion" = (Join-Path $BackupRoot "documentacion")
  "bin"           = (Join-Path $BackupRoot "bin")
  "perfil"        = (Join-Path $BackupRoot "perfil")
  "scripts"       = (Join-Path $BackupRoot "scripts")
}
Write-Step "Copiando config saneada a dotfiles (sin claves API)..."
foreach ($sub in $sources.Keys) {
  $src = $sources[$sub]
  if (-not (Test-Path -LiteralPath $src)) { continue }
  $dstBase = if ($sub) { Join-Path $DotfilesRoot $sub } else { $DotfilesRoot }
  Get-ChildItem -LiteralPath $src -Recurse -File | Where-Object { -not (Test-BadPath $_.FullName) } | ForEach-Object {
    $rel = $_.FullName.Substring($src.Length).TrimStart('\')
    $dst = Join-Path $dstBase $rel
    $dir = Split-Path $dst -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Copy-Item -LiteralPath $_.FullName -Destination $dst -Force
  }
}

# Instalador (no embebe claves; se incluye para poder restaurar desde el repo)
$instSrc = Join-Path $BackupRoot "instalar-opencode-win.ps1"
if (Test-Path -LiteralPath $instSrc) {
  Copy-Item -LiteralPath $instSrc -Destination (Join-Path $DotfilesRoot "instalar-opencode-win.ps1") -Force
}

# Excluir el respaldo historico de documentacion con encoding roto
$moji = Join-Path $DotfilesRoot "documentacion\_mojibake-backup"
if (Test-Path -LiteralPath $moji) { Remove-Item -LiteralPath $moji -Recurse -Force -ErrorAction SilentlyContinue }

Write-Ok "Config saneada copiada a dotfiles en $DotfilesRoot"

# --- 3b) Verificacion: ninguna clave API en dotfiles -----------------------
$secretPatterns = @(
  'nvapi-[A-Za-z0-9_\-]{15,}',
  '(?<![A-Za-z0-9])sk-[A-Za-z0-9]{25,}',
  'AEMET_API_KEY=[A-Za-z0-9]{15,}'
)
$textExt = @('.md', '.json', '.jsonc', '.ps1', '.cmd', '.py', '.txt', '.js', '.tsx', '.ts', '.example', '.gitignore')
$leaks = @()
Get-ChildItem -LiteralPath $DotfilesRoot -Recurse -File -Force | Where-Object {
  $textExt -contains $_.Extension.ToLower() -or $_.Name -eq '.gitignore'
} | ForEach-Object {
  $hits = Select-String -LiteralPath $_.FullName -Pattern $secretPatterns -ErrorAction SilentlyContinue
  if ($hits) { $leaks += $_.FullName }
}
if ($leaks.Count -gt 0) {
  Write-Warn2 "ATENCION: posibles claves API en dotfiles (revisar antes de commitear):"
  $leaks | ForEach-Object { Write-Warn2 "  $_" }
} else {
  Write-Ok "Verificado: sin claves API en dotfiles"
}

# --- 4) Publicacion dual-boot a F: (espejo desde D:) -----------------------
# F: es la particion Linux montada en Windows (@home/antonio). Se publica el
# respaldo completo y la copia saneada de dotfiles. En dotfiles se preserva .git
# (es un repo git real en la home de Linux).
if ($SinF) {
  Write-Step "Publicacion a F: omitida (-SinF)."
} elseif (-not (Test-Path -LiteralPath "$UnidadF\")) {
  Write-Warn2 "Unidad $UnidadF no disponible: se omite la publicacion a F:."
} else {
  Write-Step "Publicando espejo en F: (respaldo + dotfiles)..."
  Sync-Mirror -Source $BackupRoot   -Dest $DestinoFConfig
  Write-Ok  "Respaldo publicado: $DestinoFConfig"
  Sync-Mirror -Source $DotfilesRoot -Dest $DestinoFDotfiles -Keep @('.git')
  Write-Ok  "Dotfiles publicados: $DestinoFDotfiles"
  # Verificacion de claves en la copia publicada en F: (la de dotfiles)
  $leaksF = @()
  if (Test-Path -LiteralPath $DestinoFDotfiles) {
    Get-ChildItem -LiteralPath $DestinoFDotfiles -Recurse -File -Force -ErrorAction SilentlyContinue |
      Where-Object { $textExt -contains $_.Extension.ToLower() -or $_.Name -eq '.gitignore' } |
      ForEach-Object {
        if (Select-String -LiteralPath $_.FullName -Pattern $secretPatterns -ErrorAction SilentlyContinue) { $leaksF += $_.FullName }
      }
  }
  if ($leaksF.Count -gt 0) {
    Write-Warn2 "ATENCION: posibles claves API en la copia de F: (revisar):"
    $leaksF | ForEach-Object { Write-Warn2 "  $_" }
  } else {
    Write-Ok "Verificado: sin claves API en la copia de dotfiles de F:"
  }
}

Write-Ok "Backup completado."