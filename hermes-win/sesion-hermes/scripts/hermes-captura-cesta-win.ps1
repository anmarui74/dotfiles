# hermes-captura-cesta-win.ps1
# Equivalente Windows del hermes-captura-cesta.service/.timer de Linux (encargo 01/12/2026 20:35).
# SOLO LECTURA. Una muestra por ejecucion; lo lanza la tarea programada "HermesCestaGPU" cada minuto.
#
# Columnas: instante,ces,ues,headerlog,link_gen,link_width,nvlddmkm_153_delta,replays,replay_rollovers
#
# ces/ues/headerlog = NA: Windows no expone el PCI config space (offset 0x104/0x110/0x120-0x12c)
# a programas de usuario. No hay setpci/lspci en Git Bash (MINGW) y pciutils no trae backend Windows.
# Sustituto medido en su lugar: "Replays Since Reset" y "Replay Number Rollovers" de nvidia-smi -q,
# que cuentan las repeticiones del enlace PCIe (lo que producen los BadTLP/HeaderOF) y SI son legibles.
#
# Todo ASCII: PowerShell 5.1 lee .ps1 sin BOM como ANSI.

$ErrorActionPreference = 'Continue'

$dir    = Join-Path $env:LOCALAPPDATA 'hermes\state\hermes-gpu'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$nvsmi  = Join-Path $env:SystemRoot 'System32\nvidia-smi.exe'
$ahora  = Get-Date
$hora   = $ahora.ToString('yyyy-MM-dd HH:mm:ss')
$csv    = Join-Path $dir ('cesta-' + $ahora.ToString('yyyyMMdd') + '.csv')
$estado = Join-Path $dir 'cesta-estado.json'

# Rotacion: 31 ficheros
Get-ChildItem $dir -Filter 'cesta-*.csv' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -Skip 31 |
    Remove-Item -Force -ErrorAction SilentlyContinue

if (-not (Test-Path $csv)) {
    [System.IO.File]::WriteAllText($csv, "instante,ces,ues,headerlog,link_gen,link_width,nvlddmkm_153_delta,replays,replay_rollovers`r`n", (New-Object System.Text.UTF8Encoding($false)))
}

# --- generacion, ancho de enlace y replays (nvidia-smi) ---
$gen = 'NA'; $ancho = 'NA'; $replays = 'NA'; $roll = 'NA'
try {
    $raw = & $nvsmi --query-gpu=pcie.link.gen.current,pcie.link.width.current --format=csv,noheader,nounits 2>$null
    if ($LASTEXITCODE -eq 0 -and $raw) {
        $p = @(($raw -split ',') | ForEach-Object { $_.Trim() })
        if ($p.Count -ge 2) { $gen = $p[0]; $ancho = $p[1] }
    }
} catch { }
try {
    $q = & $nvsmi -q 2>$null
    foreach ($l in $q) {
        if ($l -match 'Replays Since Reset\s*:\s*(\d+)')       { $replays = $Matches[1] }
        if ($l -match 'Replay Number Rollovers\s*:\s*(\d+)')   { $roll    = $Matches[1] }
    }
} catch { }

# --- AER del config space: NA salvo que exista setpci ---
$ces = 'NA'; $ues = 'NA'; $hlog = 'NA'
$setpci = Get-Command setpci -ErrorAction SilentlyContinue
if ($setpci) {
    try {
        $bdf = (& $nvsmi --query-gpu=pci.bus_id --format=csv,noheader 2>$null).Trim()
        if ($bdf) {
            $ces  = (& $setpci -s $bdf 0x104.l 2>$null)
            $ues  = (& $setpci -s $bdf 0x110.l 2>$null)
            $hlog = ((& $setpci -s $bdf 0x120.l 0x124.l 0x128.l 0x12c.l 2>$null) -join ' ')
            if (-not $ces)  { $ces  = 'NA' }
            if (-not $ues)  { $ues  = 'NA' }
            if (-not $hlog) { $hlog = 'NA' }
        }
    } catch { $ces = 'NA'; $ues = 'NA'; $hlog = 'NA' }
}

# --- delta de eventos 153 de nvlddmkm desde la muestra anterior ---
$desde = $ahora.AddMinutes(-1)
if (Test-Path $estado) {
    try {
        $prev = (Get-Content $estado -Raw | ConvertFrom-Json).instante
        if ($prev) { $desde = [datetime]::ParseExact($prev, 'yyyy-MM-dd HH:mm:ss', $null) }
    } catch { }
}
$delta153 = 0
try {
    $evs = @(Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='nvlddmkm'; Id=153; StartTime=$desde} -ErrorAction Stop)
    $delta153 = $evs.Count
} catch { $delta153 = 0 }

# --- escribimos la muestra ---
$linea = ($hora, $ces, $ues, $hlog, $gen, $ancho, $delta153, $replays, $roll) -join ','
$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::AppendAllText($csv, $linea + "`r`n", $utf8)
[System.IO.File]::WriteAllText($estado, ('{"instante":"' + $hora + '"}'), $utf8)

# --- copia al disco compartido cada 5 minutos ---
if (($ahora.Minute % 5) -eq 0) {
    try {
        $destino = 'D:\HermesSync\diagnostico-gpu\vigia-windows'
        New-Item -ItemType Directory -Force -Path $destino | Out-Null
        Copy-Item $csv $destino -Force
    } catch { }
}
