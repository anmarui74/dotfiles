# =====================================================================
#  Perfil de PowerShell - Antonio
#  Lanzadores de OpenCode con LM Studio local (equivalente Windows de ocv)
# =====================================================================

# Codificacion UTF-8: evita que los acentos y caracteres especiales salgan
# corruptos (�) al mostrar la salida de programas externos (git, python...).
$OutputEncoding = [System.Text.Encoding]::UTF8
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
try { chcp 65001 | Out-Null } catch {}

$global:OpenCodeConfigDir = "C:\Users\anmarui74\.config\opencode"
# Directorio de perfiles alternativos (local / cloud). Ver Initialize-OcvProfileDir.
$global:OpenCodeProfilesDir = "C:\Users\anmarui74\.config\opencode-profiles"

# ---------------------------------------------------------------------
#  Servidor TTS persistente (Kokoro). Mantiene el modelo cargado en GPU
#  para que cada locucion tarde ~0.5 s en lugar de ~2 s.
# ---------------------------------------------------------------------
function Start-TtsServerIfNeeded {
    $port = if ($env:KOKORO_TTS_PORT) { [int]$env:KOKORO_TTS_PORT } else { 4210 }
    try {
        $r = Invoke-RestMethod -Uri "http://127.0.0.1:$port/health" -TimeoutSec 1 -ErrorAction Stop
        if ($r.ok) { return }
    } catch {}
    $venvpy = "$global:OpenCodeConfigDir\voice\venv\Scripts\python.exe"
    $srv = "$global:OpenCodeConfigDir\voice\kokoro-server.py"
    if ((Test-Path -LiteralPath $venvpy) -and (Test-Path -LiteralPath $srv)) {
        try {
            Start-Process -FilePath $venvpy -ArgumentList @("`"$srv`"", '--port', "$port") -WindowStyle Hidden | Out-Null
        } catch {}
    }
}

function tts-server {
    <#
    .SYNOPSIS
      Gestiona el servidor TTS persistente de Kokoro (start/stop/restart/status).
    .EXAMPLE
      tts-server status
      tts-server stop
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet('start', 'stop', 'restart', 'status')]
        [string]$Action = 'status'
    )
    & "$global:OpenCodeConfigDir\voice\tts-server.ps1" -Action $Action
}

# ---------------------------------------------------------------------
#  Perfiles de configuracion (OpenCode V2)
#  V2 NO soporta OPENCODE_CONFIG: el perfil activo se elige apuntando
#  OPENCODE_CONFIG_DIR al directorio que contiene su opencode.jsonc.
#  Cada perfil vive en %OpenCodeProfilesDir%\<perfil>\ con el JSON del
#  perfil y enlaces (junctions) a plugins/voice/scripts/... globales.
#  Requiere --standalone para que el servidor privado use ese directorio.
# ---------------------------------------------------------------------
function Initialize-OcvProfileDir {
    param(
        [Parameter(Mandatory)]
        [ValidateSet('local', 'cloud')]
        [string]$Name
    )
    $dir = Join-Path $global:OpenCodeProfilesDir $Name
    $null = New-Item -ItemType Directory -Path $dir -Force

    foreach ($sub in @('plugins', 'voice', 'scripts', 'prompts', 'data', 'node_modules')) {
        $src = Join-Path $global:OpenCodeConfigDir $sub
        $dst = Join-Path $dir $sub
        if ((Test-Path -LiteralPath $src) -and -not (Test-Path -LiteralPath $dst)) {
            try { $null = New-Item -ItemType Junction -Path $dst -Target $src -ErrorAction Stop } catch {}
        }
    }

    # tui.json (barra lateral propia) y cli.json (plugin de voz con sus atajos,
    # p. ej. Ctrl+Q = tts-stop) se refrescan en cada arranque.
    foreach ($file in @('tui.json', 'cli.json')) {
        $src = Join-Path $global:OpenCodeConfigDir $file
        if (Test-Path -LiteralPath $src) {
            Copy-Item -LiteralPath $src -Destination (Join-Path $dir $file) -Force
        }
    }

    # El JSON canonico del perfil se refresca en cada arranque.
    $src = Join-Path $global:OpenCodeConfigDir "opencode-$Name.json"
    Copy-Item -LiteralPath $src -Destination (Join-Path $dir 'opencode.jsonc') -Force
    return $dir
}

function ocv {
    <#
    .SYNOPSIS
      Arranca LM Studio + proxy 4001 + servidor TTS y abre OpenCode con la config
      GLOBAL (opencode.jsonc): todos los agentes y MCPs activos.

    .EXAMPLE
      ocv
      ocv "arreglame este bug"
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$Rest
    )

    & "$global:OpenCodeConfigDir\start-lmstudio.ps1"
    Start-TtsServerIfNeeded

    # Perfil base: sin override, se usa el directorio global (~\.config\opencode).
    if ($Rest) { opencode @Rest } else { opencode }
}

function ocv-local {
    <#
    .SYNOPSIS
      Arranca LM Studio + proxy + servidor TTS y abre OpenCode con
      opencode-local.json: solo MCPs esenciales (fetch, filesystem, memory).
      context7 y sequential_thinking deshabilitados.

    .EXAMPLE
      ocv-local
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$Rest
    )

    & "$global:OpenCodeConfigDir\start-lmstudio.ps1"
    Start-TtsServerIfNeeded

    $dir = Initialize-OcvProfileDir -Name 'local'
    $prev = $env:OPENCODE_CONFIG_DIR
    $env:OPENCODE_CONFIG_DIR = $dir
    try {
        if ($Rest) { opencode --standalone @Rest } else { opencode --standalone }
    }
    finally {
        if ($null -eq $prev) { Remove-Item Env:OPENCODE_CONFIG_DIR -ErrorAction SilentlyContinue }
        else { $env:OPENCODE_CONFIG_DIR = $prev }
    }
}

function ocv-cloud {
    <#
    .SYNOPSIS
      Abre OpenCode en modo CLOUD (sin cargar LM Studio). Usa opencode-cloud.json,
      que bloquea providers locales y desactiva el agente local. Tambien arranca
      el servidor TTS para la locucion.

    .EXAMPLE
      ocv-cloud
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$Rest
    )

    Start-TtsServerIfNeeded

    $dir = Initialize-OcvProfileDir -Name 'cloud'
    $prev = $env:OPENCODE_CONFIG_DIR
    $env:OPENCODE_CONFIG_DIR = $dir
    try {
        if ($Rest) { opencode --standalone @Rest } else { opencode --standalone }
    }
    finally {
        if ($null -eq $prev) { Remove-Item Env:OPENCODE_CONFIG_DIR -ErrorAction SilentlyContinue }
        else { $env:OPENCODE_CONFIG_DIR = $prev }
    }
}

function ocv-status {
    <#
    .SYNOPSIS
      Muestra el estado de LM Studio, el modelo cargado, el proxy local y el
      servidor TTS.
    #>
    $ErrorActionPreference = "SilentlyContinue"
    $lms = "C:\Users\anmarui74\.lmstudio\bin\lms.exe"
    $ttsPort = if ($env:KOKORO_TTS_PORT) { [int]$env:KOKORO_TTS_PORT } else { 4210 }

    Write-Host "`n=== LM Studio (puerto 1234) ===" -ForegroundColor Cyan
    try {
        Invoke-RestMethod -Uri "http://127.0.0.1:1234/v1/models" -TimeoutSec 3 | Out-Null
        Write-Host "[OK] Servidor activo" -ForegroundColor Green
    } catch {
        Write-Host "[--] Servidor no responde" -ForegroundColor Red
    }

    Write-Host "=== Modelo en VRAM ===" -ForegroundColor Cyan
    (& $lms ps 2>&1 | Out-String).Trim() | Write-Host

    Write-Host "=== Proxy 4001 ===" -ForegroundColor Cyan
    try {
        $h = Invoke-RestMethod -Uri "http://127.0.0.1:4001/health" -TimeoutSec 3
        Write-Host ("[OK] Activo -> {0} (puerto {1})" -f $h.upstream, $h.port) -ForegroundColor Green
    } catch {
        Write-Host "[--] Proxy no responde en el puerto 4001" -ForegroundColor Red
    }

    Write-Host "=== Servidor TTS (Kokoro) ===" -ForegroundColor Cyan
    try {
        $t = Invoke-RestMethod -Uri "http://127.0.0.1:$ttsPort/health" -TimeoutSec 2
        Write-Host ("[OK] Activo -> voz {0} ({1})" -f $t.voice, ($t.providers -join ', ')) -ForegroundColor Green
    } catch {
        Write-Host "[--] Servidor TTS no responde (se arrancara al locutar)" -ForegroundColor Yellow
    }
}

function timeline-completo {
    <#
    .SYNOPSIS
      Historial COMPLETO de peticiones de OpenCode (el TUI solo muestra ~6).
    .EXAMPLE
      timeline-completo
      timeline-completo -Sesiones
      timeline-completo -Buscar "bug"
      timeline-completo <sessionId>
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
        [string[]]$Rest
    )
    & "$global:OpenCodeConfigDir\scripts\timeline-completo.ps1" @Rest
}

function hw_query {
    <#
    .SYNOPSIS
      Consulta de hardware del equipo (CPU, GPU, RAM, disco, red).
    .EXAMPLE
      hw_query
      hw_query gpu
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Campo = "todo"
    )
    & "$global:OpenCodeConfigDir\scripts\hardware-query.ps1" -Campo $Campo
}


