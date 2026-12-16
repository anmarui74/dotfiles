<#
.SYNOPSIS
  Backup COMPLETO orquestado de OpenCode en Windows, en un solo comando.

.DESCRIPTION
  Port de ~/Config/opencode/backup-completo.sh (Linux). Encadena estos pasos
  y aborta en cuanto uno falla:

    1. Verificacion del setup (check-setup-completo.ps1).
    2. Verificacion de los manuales: comprobacion de cadenas (check-documentacion.ps1)
       + auditoria profunda (auditar-configuracion.ps1: versiones, TODOS los modelos
       NVIDIA, limites, compactacion y estado de las tareas programadas).
    3. Sync + grafo de memoria + auth.json + dotfiles + espejo en F:
       (backup-opencode.ps1 -SinDocs).
    4. Comparacion SHA256 activo == respaldo (check-setup-completo.ps1 -CompararActivo).
    5. Comprobacion bloqueante del espejo de Obsidian (sync-obsidian.ps1 -Check).
    6. Auditoria final: estructura, secretos en dotfiles, grafo de memoria,
       credenciales, tarea programada y log de documentacion.

  Protecciones: lock anti-concurrencia (data\backup-completo.lock) y log
  persistente con fecha/hora (data\backup-completo.log).

  Codigos de salida: 0 = correcto · 1 = fallo (backup abortado) · 2 = terminado con avisos.

.PARAMETER BackupRoot
  Raiz del respaldo (por defecto D:\Linux\Config\opencode-win).

.PARAMETER ConfigRoot
  Configuracion activa (por defecto %USERPROFILE%\.config\opencode).

.PARAMETER RetentionDays
  Dias de retencion de los backups del grafo de memoria (30 por defecto).

.PARAMETER SinDocs
  Omite la verificacion de los manuales.

.PARAMETER EstrictoDocumentacion
  Aborta si un manual esta desfasado (sin este switch solo avisa).

.PARAMETER SinEspejo
  Omite la comprobacion del espejo de Obsidian.

.PARAMETER SinF
  Omite la publicacion del espejo en F: (lo pasa a backup-opencode.ps1).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File backup-completo.ps1

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File backup-completo.ps1 -EstrictoDocumentacion
#>
[CmdletBinding()]
param(
  [string]$BackupRoot = "D:\Linux\Config\opencode-win",
  [string]$ConfigRoot = (Join-Path $env:USERPROFILE ".config\opencode"),
  [int]$RetentionDays = 30,
  [switch]$SinDocs,
  [switch]$EstrictoDocumentacion,
  [switch]$SinEspejo,
  [switch]$SinF,
  [switch]$Ayuda
)

$ErrorActionPreference = "Continue"

# Salida UTF-8 tambien al capturar procesos hijos (si no, emojis y guiones se
# convierten en "?" al pasar por la tuberia en PowerShell 5.1).
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }

if ($Ayuda) { Get-Help $MyInvocation.MyCommand.Path -Detailed; exit 0 }

$BackupScript = Join-Path $BackupRoot "scripts\backup-opencode.ps1"
$CheckScript  = Join-Path $BackupRoot "scripts\check-setup-completo.ps1"
$DocScript    = Join-Path $BackupRoot "scripts\check-documentacion.ps1"
$ObsScript    = Join-Path $BackupRoot "scripts\sync-obsidian.ps1"
$DotfilesRoot = "D:\Linux\Documentos\dotfiles\opencode-win"

$DataDir  = Join-Path $ConfigRoot "data"
$LogFile  = Join-Path $DataDir "backup-completo.log"
$LockFile = Join-Path $DataDir "backup-completo.lock"

New-Item -ItemType Directory -Path $DataDir -Force | Out-Null

$script:Avisos = 0
$script:Fallos = 0

function Write-Log {
  param([string]$Mensaje)
  Write-Host $Mensaje
  $linea = (Get-Date).ToString('dd/MM/yyyy HH:mm:ss') + " " + $Mensaje
  Add-Content -LiteralPath $LogFile -Value $linea -Encoding UTF8
}

function Write-Ok2($m)  { Write-Log ("🟢 " + $m) }
function Write-Warn3($m) { Write-Log ("🟡 " + $m) }
function Write-Err2($m) { Write-Log ("🔴 " + $m) }

function Paso {
  param([string]$Texto)
  Write-Log ""
  Write-Log ("── " + $Texto + " ──")
}

function Abortar {
  param([string]$Motivo)
  Write-Err2 $Motivo
  Write-Err2 "BACKUP ABORTADO"
  exit 1
}

# Devuelve 0 si el proceso indicado sigue vivo
function Test-ProcesoVivo {
  param([int]$Id)
  if ($Id -le 0) { return $false }
  return [bool](Get-Process -Id $Id -ErrorAction SilentlyContinue)
}

# Ejecuta un script hijo con PowerShell 5.1 en UTF-8, vuelca su salida al log
# y devuelve su codigo de salida. Los switches se pasan con valor "" (sin valor).
function Invoke-Hijo {
  param(
    [string]$Script,
    [hashtable]$Parametros = @{}
  )
  $q = $Script.Replace("'", "''")
  $partes = @()
  foreach ($k in @($Parametros.Keys)) {
    $v = [string]$Parametros[$k]
    if ($v -eq "") { $partes += ("-" + $k) }
    else { $partes += ("-" + $k + " '" + $v.Replace("'", "''") + "'") }
  }
  # "; exit $LASTEXITCODE": sin esto, al llamar al hijo con & dentro de -Command
  # PowerShell convierte cualquier salida no cero en 1 y se pierde el codigo real
  # (p. ej. el 2 = "solo avisos" de auditar-configuracion.ps1).
  $cli = "[Console]::OutputEncoding=[System.Text.Encoding]::UTF8; & '$q' " + ($partes -join " ") + "; exit `$LASTEXITCODE"
  $salida = & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $cli 2>&1
  $rc = $LASTEXITCODE
  foreach ($l in @($salida)) {
    $linea = [string]$l
    if ($linea.Length -eq 0) { continue }
    Write-Host ("   " + $linea)
    Add-Content -LiteralPath $LogFile -Value ("   " + $linea) -Encoding UTF8
  }
  if ($null -eq $rc) { $rc = 0 }
  return $rc
}

# ---------------------------------------------------------------------------
# Lock anti-concurrencia
# ---------------------------------------------------------------------------
if (Test-Path -LiteralPath $LockFile) {
  $pidPrev = 0
  try { $pidPrev = [int]((Get-Content -LiteralPath $LockFile -Raw -ErrorAction SilentlyContinue).Trim()) } catch { $pidPrev = 0 }
  if (Test-ProcesoVivo $pidPrev) {
    Write-Host "🟡 Ya hay un backup-completo en curso (pid $pidPrev). No se lanza otro." -ForegroundColor Yellow
    exit 1
  }
  Remove-Item -LiteralPath $LockFile -Force -ErrorAction SilentlyContinue
}
Set-Content -LiteralPath $LockFile -Value $PID -Encoding ASCII

try {

Write-Log "═══════════ BACKUP COMPLETO DE OPENCODE (Windows) — $((Get-Date).ToString('dd/MM/yyyy HH:mm')) ═══════════"

# --- 1/6) Verificacion del setup ------------------------------------------
Paso "1/6 · Verificacion del setup (check-setup-completo.ps1)"
if (-not (Test-Path -LiteralPath $CheckScript)) { Abortar "No se encontro check-setup-completo.ps1 en $CheckScript" }
$rc = Invoke-Hijo -Script $CheckScript -Parametros @{ BackupRoot = $BackupRoot }
if ($rc -ne 0) { Abortar "el setup no pasa la verificacion" }
Write-Ok2 "setup verificado"

# --- 2/6) Verificacion de los manuales ------------------------------------
Paso "2/6 · Verificación de los manuales (check-documentacion + auditoría profunda)"
if ($SinDocs) {
  Write-Log "⏭️  Omitida (-SinDocs)"
} elseif (-not (Test-Path -LiteralPath $DocScript)) {
  Write-Warn3 "No se encontro check-documentacion.ps1 (se continua sin verificar los manuales)"
  $script:Avisos++
} else {
  $docArgs = @{ BackupRoot = $BackupRoot; ConfigRoot = $ConfigRoot }
  if ($EstrictoDocumentacion) { $docArgs["Estricto"] = "" }
  $rc = Invoke-Hijo -Script $DocScript -Parametros $docArgs
  if ($rc -eq 0 -and -not $EstrictoDocumentacion) {
    # check-documentacion sin -Estricto devuelve 0 aunque haya desfases; se
    # detecta por el log de la ultima pasada.
    $logDoc = Join-Path $ConfigRoot "data\documentacion-check.log"
    $desfases = 0
    if (Test-Path -LiteralPath $logDoc) {
      $ultima = (Get-Content -LiteralPath $logDoc -Tail 1 -ErrorAction SilentlyContinue)
      if ($ultima -match 'check-documentacion:\s*(\d+)\s*desfase') { $desfases = [int]$Matches[1] }
    }
    if ($desfases -gt 0) {
      Write-Warn3 "Manuales con $desfases desfase(s) (se continua; usa -EstrictoDocumentacion para abortar)"
      $script:Avisos++
    } else {
      Write-Ok2 "manuales al dia"
    }
  } elseif ($rc -ne 0) {
    if ($EstrictoDocumentacion) { Abortar "manuales desfasados (modo -EstrictoDocumentacion)" }
    Write-Warn3 "Manuales con desfases (se continua)"
    $script:Avisos++
  } else {
    Write-Ok2 "manuales al dia"
  }
}

# --- 2b) Auditoria profunda: manuales vs configuracion real -----------------
# check-documentacion.ps1 solo comprueba un conjunto fijo de cadenas; esta
# auditoria contrasta ademas versiones de herramientas, TODOS los modelos NVIDIA
# declarados, limites de contexto, compactacion, tool_output y estado de las
# tareas programadas. Es no destructiva y no toca la red (salvo -Nvidia).
$AuditScript = Join-Path $BackupRoot "scripts\auditar-configuracion.ps1"
if ($SinDocs) {
  Write-Log "⏭️  Auditoria profunda omitida (-SinDocs)"
} elseif (-not (Test-Path -LiteralPath $AuditScript)) {
  Write-Warn3 "No se encontro auditar-configuracion.ps1 (se continua sin auditoria profunda)"
  $script:Avisos++
} else {
  $audArgs = @{ BackupRoot = $BackupRoot; ConfigRoot = $ConfigRoot; Quiet = "" }
  $arc = Invoke-Hijo -Script $AuditScript -Parametros $audArgs
  if ($arc -eq 0) {
    Write-Ok2 "auditoria profunda sin desfases"
  } elseif ($arc -eq 2) {
    Write-Warn3 "auditoria profunda con avisos (sin desfases)"
    $script:Avisos++
  } elseif ($EstrictoDocumentacion) {
    Abortar "auditoria profunda con desfases (modo -EstrictoDocumentacion)"
  } else {
    Write-Warn3 "auditoria profunda con desfases (se continua; usa -EstrictoDocumentacion para abortar)"
    $script:Avisos++
  }
}

# --- 3/6) Sync + grafo + auth + dotfiles + F: ------------------------------
Paso "3/6 · Sync a D:\Config, grafo de memoria, auth.json, dotfiles y espejo F:"
if (-not (Test-Path -LiteralPath $BackupScript)) { Abortar "No se encontro backup-opencode.ps1 en $BackupScript" }
$args3 = @{ BackupRoot = $BackupRoot; RetentionDays = "$RetentionDays"; SinDocs = "" }
if ($SinF) { $args3["SinF"] = "" }
$rc = Invoke-Hijo -Script $BackupScript -Parametros $args3
if ($rc -ne 0) { Abortar "backup-opencode.ps1 fallo" }
Write-Ok2 "sincronizacion, grafo, credenciales y dotfiles completados"

# --- 4/6) Comparacion activo == respaldo ----------------------------------
Paso "4/6 · Comparacion activo == respaldo (SHA256)"
$rc = Invoke-Hijo -Script $CheckScript -Parametros @{ BackupRoot = $BackupRoot; CompararActivo = "" }
if ($rc -ne 0) { Abortar "la comparacion activo == respaldo encontro diferencias" }
Write-Ok2 "activo == respaldo"

# --- 5/6) Espejo de Obsidian bloqueante -----------------------------------
Paso "5/6 · Comprobacion del espejo de Obsidian (sync-obsidian.ps1 -Check)"
if ($SinEspejo) {
  Write-Log "⏭️  Omitida (-SinEspejo)"
} elseif (-not (Test-Path -LiteralPath $ObsScript)) {
  Write-Warn3 "No se encontro sync-obsidian.ps1 (no se verifica el vault)"
  $script:Avisos++
} else {
  $rc = Invoke-Hijo -Script $ObsScript -Parametros @{ Check = ""; Quiet = "" }
  if ($rc -eq 0) {
    Write-Ok2 "vault de Obsidian sin desfases"
  } elseif ($rc -eq 2) {
    Write-Warn3 "vault de Obsidian no encontrado (¿MEGA desmontado?). Usa -SinEspejo para omitir."
    $script:Avisos++
  } else {
    Abortar "el vault de Obsidian tiene desfases (ejecuta: powershell -File $ObsScript)"
  }
}

# --- 6/6) Auditoria final -------------------------------------------------
Paso "6/6 · Auditoria final (estructura, secretos, grafo, credenciales y tarea)"

$audFallos = @()
$audAvisos = @()
$audOks    = @()

# 1) Estructura del respaldo: nada de configs sueltos en la raiz
foreach ($patron in @("opencode*.json", "cli.json")) {
  foreach ($p in (Get-ChildItem -LiteralPath $BackupRoot -Filter $patron -File -ErrorAction SilentlyContinue)) {
    $audFallos += ("config suelto en la raiz del respaldo: " + $p.Name)
  }
}
if ($audFallos.Count -eq 0) { $audOks += "sin configs sueltos en la raiz del respaldo" }

# Espejos planos de la raiz
foreach ($f in @("AGENTS.md", "README.md")) {
  if (Test-Path -LiteralPath (Join-Path $BackupRoot $f)) { $audOks += ("espejo raiz: " + $f) }
  else { $audFallos += ("falta el espejo " + $f + " en la raiz del respaldo") }
}

# 2) Credenciales y .env en el respaldo (no en dotfiles)
if (Test-Path -LiteralPath (Join-Path $BackupRoot "auth.json")) { $audOks += "auth.json en el respaldo" }
else { $audFallos += "falta auth.json en la raiz del respaldo (credenciales de proveedores)" }
if (Test-Path -LiteralPath (Join-Path $BackupRoot "config\.env")) { $audOks += ".env en el respaldo" }
else { $audAvisos += "no hay .env en config\ del respaldo" }

# 3) Secretos en la copia de dotfiles (los .md pueden citar patrones)
if (-not (Test-Path -LiteralPath $DotfilesRoot)) {
  $audAvisos += "no existe la copia de dotfiles (¿primer backup?)"
} else {
  $patrones = @(
    'nvapi-[A-Za-z0-9_\-]{15,}',
    '(?<![A-Za-z0-9])sk-[A-Za-z0-9]{25,}',
    'AEMET_API_KEY=[A-Za-z0-9]{15,}'
  )
  $encontrados = @()
  Get-ChildItem -LiteralPath $DotfilesRoot -Recurse -File -Force -ErrorAction SilentlyContinue |
    Where-Object { $_.Extension.ToLower() -ne '.md' -and $_.FullName -notmatch '\\node_modules\\|\\\.git\\' -and $_.Length -lt 5MB } |
    ForEach-Object {
      if (Select-String -LiteralPath $_.FullName -Pattern $patrones -ErrorAction SilentlyContinue) {
        $encontrados += $_.FullName.Substring($DotfilesRoot.Length).TrimStart('\')
      }
    }
  if ($encontrados.Count -gt 0) { $audFallos += ("claves de API en dotfiles: " + ($encontrados -join ", ")) }
  else { $audOks += "dotfiles sin claves de API" }

  foreach ($nombre in @("service.json", ".env", "auth.json")) {
    foreach ($p in (Get-ChildItem -LiteralPath $DotfilesRoot -Filter $nombre -Recurse -File -Force -ErrorAction SilentlyContinue)) {
      $audFallos += ("fichero sensible en dotfiles: " + $p.FullName.Substring($DotfilesRoot.Length).TrimStart('\'))
    }
  }
  foreach ($d in @("credenciales", "backups")) {
    foreach ($p in (Get-ChildItem -LiteralPath $DotfilesRoot -Filter $d -Directory -Recurse -Force -ErrorAction SilentlyContinue)) {
      $audFallos += ("carpeta sensible en dotfiles: " + $p.FullName.Substring($DotfilesRoot.Length).TrimStart('\'))
    }
  }
  if (-not ($audFallos | Where-Object { $_ -like "*dotfiles*" })) { $audOks += "dotfiles sin ficheros sensibles" }
}

# 4) Grafo de memoria: activo, respaldo y una sola copia en dotfiles
$memAct = Join-Path $ConfigRoot "data\memory\memory.jsonl"
$memRes = Join-Path $BackupRoot "data\memory\memory.jsonl"
if (-not (Test-Path -LiteralPath $memAct)) { $audFallos += "no existe el grafo de memoria activo" }
elseif (-not (Test-Path -LiteralPath $memRes)) { $audFallos += "no existe la copia estable del grafo en el respaldo" }
else { $audOks += "grafo de memoria en activo y respaldo" }

if (Test-Path -LiteralPath $DotfilesRoot) {
  $copias = @(Get-ChildItem -LiteralPath (Join-Path $DotfilesRoot "data\memory") -Filter "*.jsonl" -File -ErrorAction SilentlyContinue)
  if ($copias.Count -gt 1) { $audFallos += ("el grafo esta duplicado en dotfiles (" + $copias.Count + " copias)") }
  elseif ($copias.Count -eq 1) { $audOks += "una sola copia del grafo en dotfiles" }
}

# 5) Tarea programada apuntando al orquestador
try {
  $tarea = Get-ScheduledTask -TaskName "OpenCode-Backup" -ErrorAction Stop
  $accion = @($tarea.Actions)[0]
  if ($accion.Arguments -like "*backup-completo.ps1*") { $audOks += "tarea OpenCode-Backup apunta a backup-completo.ps1" }
  elseif ($accion.Arguments -like "*backup-opencode.ps1*") { $audAvisos += "la tarea OpenCode-Backup aun llama a backup-opencode.ps1 (sin auditoria final)" }
  else { $audAvisos += "la tarea OpenCode-Backup usa un comando inesperado" }
  if ($tarea.State -eq "Disabled") { $audAvisos += "la tarea OpenCode-Backup esta deshabilitada" }
} catch {
  $audAvisos += "no existe la tarea programada OpenCode-Backup"
}

# 6) Log de documentacion presente
$logDoc2 = Join-Path $ConfigRoot "data\documentacion-check.log"
if (Test-Path -LiteralPath $logDoc2) { $audOks += "log de verificacion de manuales presente" }
else { $audAvisos += "no hay log de verificacion de manuales" }

foreach ($o in $audOks)    { Write-Log ("   OK:    " + $o) }
foreach ($a in $audAvisos) { Write-Log ("   AVISO: " + $a) }
foreach ($f in $audFallos) { Write-Log ("   FALLO: " + $f) }

if ($audFallos.Count -gt 0) {
  $script:Fallos += $audFallos.Count
  Abortar "la auditoria final encontro $($audFallos.Count) fallo(s) (ver lineas FALLO de arriba)"
} elseif ($audAvisos.Count -gt 0) {
  $script:Avisos += $audAvisos.Count
  Write-Warn3 "auditoria con $($audAvisos.Count) aviso(s): revisar y corregir antes de publicar"
} else {
  Write-Ok2 "auditoria final correcta ($($audOks.Count) comprobaciones)"
}

# --- Resumen ---------------------------------------------------------------
Write-Log ""
if ($script:Avisos -gt 0) {
  Write-Log ("🟡 BACKUP COMPLETADO CON " + $script:Avisos + " AVISO(S) — revisa " + $LogFile)
  exit 2
}
Write-Log "🟢🟢🟢 BACKUP COMPLETO CORRECTO: setup · manuales · sync · hash · espejo · auditoria · dotfiles"
exit 0

}
finally {
  Remove-Item -LiteralPath $LockFile -Force -ErrorAction SilentlyContinue
}
