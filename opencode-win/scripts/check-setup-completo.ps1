<#
.SYNOPSIS
  Verifica la integridad del setup de OpenCode Windows antes de generar el backup.

.DESCRIPTION
  Equivalente Windows del check-setup-completo.sh de Linux. Comprueba:
    1. Sintaxis del instalador (parser de PowerShell)
    2. Estructura del backup completa (config, perfil, scripts, bin, documentacion, data)
    3. Que TODOS los .ps1 parsean sin errores
    4. PSScriptAnalyzer del instalador (sin errores)
    5. Comandos requeridos presentes (winget, npm, node, python, lms)

  Devuelve 0 si todo OK (con o sin avisos) y 1 si hay errores -> el backup debe abortar.

.PARAMETER BackupRoot
  Raiz del backup (por defecto D:\Linux\Config\opencode-win).
#>
[CmdletBinding()]
param(
  [string]$BackupRoot = "D:\Linux\Config\opencode-win",
  [switch]$CompararActivo
)

$ErrorActionPreference = "Continue"
$script:errors = @()
$script:warnings = @()

function OK($m)   { Write-Host "  [OK]   $m" -ForegroundColor Green }
function WARN2($m){ Write-Host "  [WARN] $m" -ForegroundColor Yellow; $script:warnings += $m }
function ERR2($m) { Write-Host "  [ERR]  $m" -ForegroundColor Red; $script:errors += $m }

Write-Host "== Verificando el setup de OpenCode (Windows) ==" -ForegroundColor Cyan

# --- 1) Sintaxis del instalador -------------------------------------------
$inst = Join-Path $BackupRoot "instalar-opencode-win.ps1"
if (-not (Test-Path -LiteralPath $inst)) {
  ERR2 "No existe el instalador: $inst"
} else {
  $e = $null
  [System.Management.Automation.Language.Parser]::ParseFile($inst, [ref]$null, [ref]$e) | Out-Null
  if ($e.Count -eq 0) { OK "Sintaxis del instalador" }
  else { ERR2 "Sintaxis del instalador: $($e[0].Message) (L$($e[0].Extent.StartLineNumber))" }
}

# --- 2) Estructura ---------------------------------------------------------
foreach ($d in @("config", "perfil", "scripts", "bin", "documentacion", "data\memory")) {
  if (Test-Path -LiteralPath (Join-Path $BackupRoot $d)) { OK "Carpeta: $d" }
  else { ERR2 "Falta la carpeta: $d" }
}
foreach ($f in @("AGENTS.md", "README.md")) {
  if (Test-Path -LiteralPath (Join-Path $BackupRoot $f)) { OK "Fichero: $f" }
  else { ERR2 "Falta el fichero: $f" }
}
# Credenciales de proveedores (NVIDIA / OpenCode GO): imprescindibles tras reinstalar
if (Test-Path -LiteralPath (Join-Path $BackupRoot "auth.json")) { OK "auth.json (credenciales)" }
else { ERR2 "Falta auth.json en la raiz del respaldo (credenciales de proveedores)" }

# Ficheros clave de config
foreach ($f in @("opencode.jsonc", "opencode-local.json", "opencode-cloud.json", "tui.json", "cli.json", "AGENTS.md", "README.md", "lmstudio-proxy.py", "start-lmstudio.ps1", ".env", ".gitignore")) {
  $p = Join-Path $BackupRoot "config\$f"
  if (Test-Path -LiteralPath $p) { OK "config: $f" } else { ERR2 "Falta en config: $f" }
}

# Lanzadores .cmd y sus dependencias (Hermes: hvoz/nvidia y adaptadores STT/TTS)
foreach ($f in @(
    "ocv.cmd", "ocv-local.cmd", "ocv-cloud.cmd", "ocv-status.cmd", "timeline-completo.cmd",
    "hw_query.cmd", "hvoz.cmd", "backup-hermes.cmd", "hermes-auditoria-win.cmd",
    "hermes-voz.py", "hermes-whisper-stt.py", "hermes-kokoro-tts.py",
    "hermes-backup", "hvoz", "nvidia.bat"
  )) {
  $p = Join-Path $BackupRoot "bin\$f"
  if (Test-Path -LiteralPath $p) { OK "bin: $f" } else { ERR2 "Falta en bin: $f" }
}

# Plugin de voz (con entrada V2 tui.js) y stack de voz (scripts)
foreach ($f in @(
    "opencode-voice-modified\index.js",
    "opencode-voice-modified\tui.js",
    "opencode-voice-modified\package.json",
    "voice\speak.ps1",
    "voice\kokoro-tts.py",
    "voice\kokoro-server.py",
    "voice\tts-server.ps1",
    "voice\stt.ps1"
  )) {
  $p = Join-Path $BackupRoot "config\$f"
  if (Test-Path -LiteralPath $p) { OK "voz: $f" } else { ERR2 "Falta en config: $f" }
}

# Plugin TUI de la barra lateral (auto-descubierto por V2)
$sidebar = Join-Path $BackupRoot "config\plugins\antonio.sidebar-mimo\tui.tsx"
if (Test-Path -LiteralPath $sidebar) { OK "plugin sidebar: antonio.sidebar-mimo" }
else { ERR2 "Falta el plugin de barra lateral en config\plugins\antonio.sidebar-mimo\tui.tsx" }

# --- 2b) Cobertura del instalador ------------------------------------------
# Todo fichero activo desplegable (salvo los de ejecucion) debe estar cubierto
# por el instalador; si no, una reinstalacion desde limpio lo perderia.
$ConfigRoot = Join-Path $env:USERPROFILE ".config\opencode"
if (Test-Path -LiteralPath $ConfigRoot) {
  $instTxt = [System.IO.File]::ReadAllText($inst, [System.Text.Encoding]::UTF8)
  $runtime = @('node_modules', 'data', 'opencode.db', 'service.json')
  foreach ($f in (Get-ChildItem -LiteralPath $ConfigRoot -File -ErrorAction SilentlyContinue)) {
    if ($runtime -contains $f.Name) { continue }
    if ($instTxt.IndexOf($f.Name, [System.StringComparison]::Ordinal) -lt 0) {
      ERR2 "El instalador no despliega el fichero activo: $($f.Name)"
    } else {
      OK "instalador cubre: $($f.Name)"
    }
  }
  foreach ($d in @('voice', 'opencode-voice-modified', 'plugins', 'prompts', 'scripts')) {
    if ($instTxt.IndexOf('"' + $d + '"', [System.StringComparison]::Ordinal) -lt 0 -and
        $instTxt.IndexOf($d + '\', [System.StringComparison]::Ordinal) -lt 0) {
      WARN2 "El instalador no menciona la carpeta: $d"
    } else {
      OK "instalador cubre la carpeta: $d"
    }
  }
} else {
  ERR2 "No existe la configuracion activa: $ConfigRoot"
}

# --- 2c) Comparacion activo vs respaldo (post-sync, -CompararActivo) -------
# Tras sincronizar, el respaldo debe ser identico a la config activa. Se
# compara por hash: config\, scripts\, perfil\, bin\ y los espejos de la raiz.
if ($CompararActivo -and (Test-Path -LiteralPath $ConfigRoot)) {
  $script:cmpOk  = 0
  $script:cmpDif = 0

  function Test-Par([string]$Origen, [string]$Destino) {
    if (-not (Test-Path -LiteralPath $Origen)) { return }
    if (-not (Test-Path -LiteralPath $Destino)) {
      ERR2 "Falta en el respaldo: $Destino"
      $script:cmpDif++
      return
    }
    $h1 = (Get-FileHash -LiteralPath $Origen -Algorithm SHA256).Hash
    $h2 = (Get-FileHash -LiteralPath $Destino -Algorithm SHA256).Hash
    if ($h1 -ne $h2) {
      ERR2 "Desfase activo/respaldo: $Destino"
      $script:cmpDif++
    } else {
      $script:cmpOk++
    }
  }

  $activos = Get-ChildItem -LiteralPath $ConfigRoot -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object {
      $_.FullName -notmatch '\\node_modules\\' -and
      $_.FullName -notmatch '\\voice\\venv\\' -and
      $_.FullName -notmatch '\\__pycache__\\' -and
      $_.FullName -notmatch '\\data\\(?!memory\\)' -and
      $_.Name -notin @('opencode.db', 'service.json') -and
      $_.Name -notlike '*.bak*' -and
      $_.Name -notlike '*.log' -and
      $_.Name -notlike '*.pyc'
    }
  foreach ($f in $activos) {
    $rel = $f.FullName.Substring($ConfigRoot.Length).TrimStart('\')
    if ($rel -like 'scripts\*') {
      Test-Par $f.FullName (Join-Path $BackupRoot $rel)
    } elseif ($rel -eq 'data\memory\memory.jsonl') {
      Test-Par $f.FullName (Join-Path $BackupRoot 'config\data\memory\memory.jsonl')
    } else {
      Test-Par $f.FullName (Join-Path $BackupRoot ('config\' + $rel))
    }
  }

  # Perfil de PowerShell
  $profAct = Join-Path $env:USERPROFILE 'OneDrive\Documentos\WindowsPowerShell\Microsoft.PowerShell_profile.ps1'
  Test-Par $profAct (Join-Path $BackupRoot 'perfil\Microsoft.PowerShell_profile.ps1')

  # Lanzadores .cmd y dependencias de Hermes
  $binAct = Join-Path $env:USERPROFILE '.local\bin'
  $binExtras = @('hermes-voz.py', 'hermes-whisper-stt.py', 'hermes-kokoro-tts.py', 'hermes-backup', 'hvoz', 'nvidia.bat')
  if (Test-Path -LiteralPath $binAct) {
    foreach ($f in (Get-ChildItem -LiteralPath $binAct -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -like '*.cmd' -or $binExtras -contains $_.Name })) {
      Test-Par $f.FullName (Join-Path $BackupRoot ('bin\' + $f.Name))
    }
  }

  # Espejos planos de la raiz del esquema
  Test-Par (Join-Path $ConfigRoot 'AGENTS.md') (Join-Path $BackupRoot 'AGENTS.md')
  Test-Par (Join-Path $ConfigRoot 'README.md') (Join-Path $BackupRoot 'README.md')

  if ($script:cmpDif -eq 0) {
    OK "activo == respaldo ($($script:cmpOk) ficheros identicos)"
  } else {
    ERR2 "activo != respaldo: $($script:cmpDif) fichero(s) con desfase o ausentes"
  }
}

# --- 3) Parseo de todos los .ps1 ------------------------------------------
$ps1 = Get-ChildItem $BackupRoot -Recurse -Filter "*.ps1" -File -ErrorAction SilentlyContinue
foreach ($p in $ps1) {
  $e = $null
  [System.Management.Automation.Language.Parser]::ParseFile($p.FullName, [ref]$null, [ref]$e) | Out-Null
  if ($e.Count -eq 0) { OK "parse OK: $($p.Name)" }
  else { ERR2 "parse ERROR: $($p.Name) -> $($e[0].Message)" }
}

# --- 4) PSScriptAnalyzer del instalador (solo errores) --------------------
if (Get-Module -ListAvailable -Name PSScriptAnalyzer) {
  Import-Module PSScriptAnalyzer -ErrorAction SilentlyContinue
  $issues = Invoke-ScriptAnalyzer -Path $inst -Severity Error
  if ($issues) { $issues | ForEach-Object { ERR2 "PSScriptAnalyzer: $($_.Message) (L$($_.Line))" } }
  else { OK "PSScriptAnalyzer del instalador (sin errores)" }
} else {
  WARN2 "PSScriptAnalyzer no instalado (se omite)"
}

# --- 5) Comandos requeridos -----------------------------------------------
foreach ($c in @("winget", "npm", "node", "python")) {
  if (Get-Command $c -ErrorAction SilentlyContinue) { OK "comando: $c" } else { ERR2 "falta el comando: $c" }
}
$lms = Join-Path $env:USERPROFILE ".lmstudio\bin\lms.exe"
if (Test-Path -LiteralPath $lms) { OK "lms.exe" } else { ERR2 "falta lms.exe" }
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { WARN2 "git no instalado (el instalador lo instala con winget)" }

# --- Resultado -------------------------------------------------------------
Write-Host ""
if ($script:errors.Count -gt 0) {
  Write-Host "RESULTADO: $($script:errors.Count) error(es), $($script:warnings.Count) aviso(s) -> BACKUP ABORTADO" -ForegroundColor Red
  exit 1
}
Write-Host "RESULTADO: OK ($($script:warnings.Count) aviso(s))" -ForegroundColor Green
exit 0
