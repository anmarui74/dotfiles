# Vigia GPU para Windows - Hermes
# Equivalente Windows del hermes-vigia-gpu.service de Linux.
# SOLO LECTURA: consulta nvidia-smi y el registro de eventos. No cambia nada.
#
# Que hace:
#   - Muestrea pstate, generacion y ancho del enlace PCIe, potencia, temperatura y uso.
#   - Muestreo rapido (3 s) los primeros 15 minutos tras el arranque: es cuando se producen
#     las desconexiones. Despues baja a 30 s para no molestar.
#   - Si nvidia-smi deja de responder (la GPU se ha ido del bus) lo anota como GPU_NO_RESPONDE
#     y pasa a muestrear cada segundo durante un minuto para ver la recuperacion.
#   - Cada minuto revisa el registro de eventos en busca de desconexiones (evento 153 de
#     nvlddmkm, 20003 de UserPnp, 4101 de Display) y las anota con su hora exacta.
#   - Rota por dia y conserva los ultimos 40 ficheros.

$ErrorActionPreference = 'Continue'

$dir = Join-Path $env:LOCALAPPDATA 'hermes\state\hermes-gpu'
New-Item -ItemType Directory -Force -Path $dir | Out-Null

# Evitar dos instancias: si el fichero de bloqueo esta cogido, ya hay un vigia corriendo
$lockPath = Join-Path $dir 'vigia.lock'
try {
    $lock = [System.IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
} catch {
    exit
}

$nvsmi  = Join-Path $env:SystemRoot 'System32\nvidia-smi.exe'
$log    = Join-Path $dir 'eventos.txt'
$inicio = Get-Date

function Anotar([string]$msg) {
    $linea = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $msg
    Add-Content -Path $log -Value $linea -Encoding UTF8
}

function FicheroCsv {
    $f = Join-Path $dir ('gpu-' + (Get-Date -Format 'yyyyMMdd') + '.csv')
    if (-not (Test-Path $f)) {
        Set-Content -Path $f -Value 'hora,pstate,gen_act,gen_max,ancho,potencia_W,temp_C,uso_pct,mem_MB,nota' -Encoding UTF8
    }
    return $f
}

# Rotacion: conservar los 40 CSV mas recientes
Get-ChildItem $dir -Filter 'gpu-*.csv' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -Skip 40 |
    Remove-Item -Force -ErrorAction SilentlyContinue

$info = & $nvsmi --query-gpu=name,driver_version,pcie.link.gen.max,pcie.link.width.max --format=csv,noheader 2>$null
Anotar ('--- vigia iniciado --- GPU: ' + ($info -join ' | '))
Anotar ('directorio: ' + $dir)

$ultimoChequeoEv = (Get-Date).AddMinutes(-5)
$ultimaCopia     = (Get-Date).AddMinutes(-10)
$genAnterior     = $null
$pstateAnterior  = $null
$caidaActiva     = $false
$hastaRapido     = $null

while ($true) {

    $ahora    = Get-Date
    $edadMin  = ($ahora - $inicio).TotalMinutes
    $intervalo = if ($edadMin -lt 15) { 3 } else { 30 }
    if ($hastaRapido -and $ahora -lt $hastaRapido) { $intervalo = 1 }

    $hora = $ahora.ToString('yyyy-MM-dd HH:mm:ss')
    $nota = ''

    try {
        $raw = & $nvsmi --query-gpu=pstate,pcie.link.gen.current,pcie.link.gen.max,pcie.link.width.current,power.draw,temperature.gpu,utilization.gpu,memory.used --format=csv,noheader,nounits 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($raw)) { throw 'nvidia-smi sin respuesta' }

        $p = @(($raw -split ',') | ForEach-Object { $_.Trim() })
        $gen = $p[1]

        # Despertar: se estaba en reposo (P8) y deja de estarlo -> foto de quien la despierta.
        # Se llama en linea (~4 s de contadores): la foto sale pegada al despertar y solo
        # cuesta tiempo en las transiciones, no en cada muestra.
        $pst = $p[0]
        if ($pstateAnterior -eq 'P8' -and $pst -ne 'P8') {
            try {
                $foto = Join-Path $PSScriptRoot 'hermes-vigia-gpu-despertar.ps1'
                if (Test-Path $foto) { & $foto -Trans $pst -Hora $hora.Substring(11) }
            } catch { }
        }
        $pstateAnterior = $pst

        if ($caidaActiva) {
            Anotar ('GPU DE VUELTA  (gen ' + $gen + ', ' + $p[4] + ' W)')
            $caidaActiva = $false
            $hastaRapido = (Get-Date).AddSeconds(60)
            $nota = 'vuelta'
        }

        if ($genAnterior -and $gen -ne $genAnterior) {
            $nota = if ($nota) { $nota + '+gen' } else { 'gen_cambio' }
            Anotar ('CAMBIO DE GENERACION DEL ENLACE: Gen' + $genAnterior + ' -> Gen' + $gen)
        }
        $genAnterior = $gen

        $linea = $hora + ',' + ($p -join ',') + ',' + $nota
    }
    catch {
        if (-not $caidaActiva) {
            Anotar '=== GPU NO RESPONDE (nvidia-smi ha fallado) ==='
            $caidaActiva = $true
            $pstateAnterior = $null
            $hastaRapido = (Get-Date).AddSeconds(60)
            try {
                $dev = Get-PnpDevice -Class Display -ErrorAction SilentlyContinue |
                       ForEach-Object { $_.Status + ' ' + $_.FriendlyName }
                Anotar ('   estado de los dispositivos de pantalla: ' + ($dev -join ' / '))
            } catch { }
        }
        $linea = $hora + ',,,,,,,,,GPU_NO_RESPONDE'
    }

    Add-Content -Path (FicheroCsv) -Value $linea -Encoding UTF8

    # Revision del registro de eventos (cada minuto)
    if (((Get-Date) - $ultimoChequeoEv).TotalSeconds -ge 60) {
        try {
            $evs = Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$ultimoChequeoEv} -ErrorAction SilentlyContinue |
                   Where-Object { $_.Id -in 153,20003,4101 -or $_.ProviderName -eq 'nvlddmkm' }
            foreach ($e in $evs) {
                Anotar ('EVENTO ' + $e.TimeCreated.ToString('HH:mm:ss') + '  id=' + $e.Id + '  ' + $e.ProviderName)
            }
            $wk = Get-ChildItem 'C:\Windows\LiveKernelReports' -Recurse -Filter *.dmp -ErrorAction SilentlyContinue |
                  Where-Object { $_.LastWriteTime -gt $ultimoChequeoEv }
            foreach ($w in $wk) {
                Anotar ('VOLCADO ' + $w.LastWriteTime.ToString('HH:mm:ss') + '  ' + $w.Name)
            }
        } catch { }
        $ultimoChequeoEv = Get-Date

        # Cada 5 minutos se deja una copia en el disco compartido para que la vea el lado Linux
        if (((Get-Date) - $ultimaCopia).TotalMinutes -ge 5) {
            try {
                $destino = 'D:\HermesSync\diagnostico-gpu\vigia-windows'
                New-Item -ItemType Directory -Force -Path $destino | Out-Null
                Copy-Item $log (Join-Path $destino 'eventos.txt') -Force
                Copy-Item (FicheroCsv) $destino -Force
            } catch { }
            $ultimaCopia = Get-Date
        }
    }

    Start-Sleep -Seconds $intervalo
}
