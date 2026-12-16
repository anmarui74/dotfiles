# Foto del despertar de la GPU (16/12/2026) - Hermes
# La lanza el vigia (hermes-vigia-gpu-win.ps1) cuando la tarjeta pasa de P8 (reposo) a P0/P2/P5.
# Anota QUE proceso la despierta usando los contadores de rendimiento de Windows:
#   - \GPU Engine(*)\Utilization Percentage   -> motores (3d, copy, video...) activos por pid
#   - \GPU Process Memory(*)\Dedicated Usage  -> memoria dedicada por pid (la de la NVIDIA)
# Los nombres de instancia son pid_<numero>_luid_...; se suma por pid. SOLO LECTURA.
# Va en proceso aparte porque los contadores tardan ~4 s y no debe frenar el muestreo del vigia.
param(
    [string]$Trans = '',
    [string]$Hora = '',
    [string]$Log = ''
)

$ErrorActionPreference = 'Continue'
$dir = Join-Path $env:LOCALAPPDATA 'hermes\state\hermes-gpu'
if (-not $Log) { $Log = Join-Path $dir 'eventos.txt' }

function Anotar([string]$msg) {
    $linea = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $msg
    Add-Content -Path $Log -Value $linea -Encoding UTF8
}

function NombreDePid([int]$id) {
    try { return (Get-Process -Id $id -ErrorAction Stop).ProcessName } catch { return '?' }
}

$mq = @{}
try {
    $cm = Get-Counter '\GPU Process Memory(*)\Dedicated Usage' -MaxSamples 1 -ErrorAction Stop
    foreach ($s in $cm.CounterSamples) {
        if ($s.InstanceName -match '^pid_(\d+)_') {
            $id = [int]$Matches[1]
            if ($mq.ContainsKey($id)) { $mq[$id] = $mq[$id] + [double]$s.CookedValue }
            else { $mq[$id] = [double]$s.CookedValue }
        }
    }
} catch { }

$mc = @{}
try {
    $ce = Get-Counter '\GPU Engine(*)\Utilization Percentage' -MaxSamples 1 -ErrorAction Stop
    foreach ($s in $ce.CounterSamples) {
        if ($s.InstanceName -match '^pid_(\d+)_') {
            $id = [int]$Matches[1]
            if ($mc.ContainsKey($id)) { $mc[$id] = $mc[$id] + [double]$s.CookedValue }
            else { $mc[$id] = [double]$s.CookedValue }
        }
    }
} catch { }

$uso = @()
foreach ($t in @($mc.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 4)) {
    if ($t.Value -lt 0.05) { continue }
    $uso += ('pid ' + $t.Key + ' ' + (NombreDePid $t.Key) + ' ' + ([math]::Round($t.Value, 1)) + '%')
}
$mem = @()
foreach ($t in @($mq.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 4)) {
    if ($t.Value -lt 52428800) { continue }
    $mem += ('pid ' + $t.Key + ' ' + (NombreDePid $t.Key) + ' ' + [int]($t.Value / 1MB) + 'MB')
}
$txtU = '(nada >0,05%)'
if ($uso.Count -gt 0) { $txtU = ($uso -join ', ') }
$txtM = '(nada >50MB)'
if ($mem.Count -gt 0) { $txtM = ($mem -join ', ') }

Anotar ('DESPERTAR P8 -> ' + $Trans + ' (visto a las ' + $Hora + ') | motores: ' + $txtU + ' | memoria dedicada: ' + $txtM)
