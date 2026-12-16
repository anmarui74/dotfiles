# hermes-rescate-gpu-win.ps1
# Rescate de la GPU cuando se cae del bus PCIe (Xid 79 / "GPU has fallen off the bus" /
# "No devices were found"). Lo lanza una tarea programada como SYSTEM cada minuto,
# pero tambien se puede ejecutar a mano para probarlo.
#
# Secuencia, de menos a mas invasiva:
#   1. nvidia-smi --gpu-reset        reset por software
#   2. pnputil /restart-device       re-enumera el dispositivo en el bus PCIe
#      ATajo: si el reset dice "GPU is lost" / "No devices were found", la tarjeta ya no
#      esta en el bus: 2 y 2b no pueden recuperarla y el restart-device puede disparar un
#      bugcheck 0x113 (13/12/2026: 11 minutos de pantalla negra). En ese caso se va directo
#      al paso 3.
#   3. shutdown /r /f /t <segundos>  reinicio ORDENADO y FORZADO (nunca el boton de la torre).
#      Va con /f porque con la GPU muerta ninguna aplicacion responde al cierre.
#      La pantalla se queda en negro: no hay nadie para pulsar ni cancelar, asi que
#      el equipo tiene que salir solo. Freno antibucle: 3 reinicios por hora como maximo.
#
# Solo actua si nvidia-smi falla N veces seguidas Y se cumple UNA de estas tres:
#   - el dispositivo NVIDIA no esta OK en PnP,
#   - hay un evento de caida reciente en el registro,
#   - nvidia-smi lleva sin responder >= MinutosParaConfirmar minutos.
#
# La tercera condicion es imprescindible. En la caida real del 10/12/2026 la GPU se
# fue del bus a las 07:14 y el PnP siguio diciendo OK sin ningun evento del driver:
# el rescate se abstuvo 31 veces seguidas y hubo que apagar con el boton de la torre.
# Un driver atontado se recupera en segundos; media hora sin respuesta es una caida.
#
# Modos:
#   rescate    (por defecto) cuenta fallos y, al llegar al umbral, rescata.
#   comprobar  un solo chequeo: cuenta el fallo y sale. Para pruebas.
#   observar   chequeo completo, escribe lo que haria y no ejecuta nada.
#
# Salidas: rescate-gpu.txt y eventos.txt en %LOCALAPPDATA%\hermes\state\hermes-gpu

param(
    [ValidateSet('comprobar','rescate','observar','aviso')]
    [string]$Modo = 'rescate',
    [int]$FallosNecesarios = 3,
    [int]$MinutosParaConfirmar = 2,
    [int]$CuentaAtras = 15,
    [switch]$SinReinicio,
    [switch]$Simular,
    [switch]$SimularGpuPerdida,
    [switch]$ForzarFallo,
    [string]$DirEstado = ''
)

$ErrorActionPreference = 'Continue'

$dirEstado  = if ([string]::IsNullOrWhiteSpace($DirEstado)) {
                  Join-Path $env:LOCALAPPDATA 'hermes\state\hermes-gpu'
              } else { $DirEstado }
New-Item -ItemType Directory -Force -Path $dirEstado | Out-Null
$logEventos = Join-Path $dirEstado 'eventos.txt'
$logRescate = Join-Path $dirEstado 'rescate-gpu.txt'
$fEstado    = Join-Path $dirEstado 'rescate-estado.json'
$nvsmi      = Join-Path $env:SystemRoot 'System32\nvidia-smi.exe'
$utf8       = New-Object System.Text.UTF8Encoding($false)

# Evitar dos instancias solapadas (la tarea corre cada minuto y el rescate puede tardar)
$lockPath = Join-Path $dirEstado 'rescate.lock'
try { $lock = [System.IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None') } catch { exit 0 }

# Latido: prueba de que la tarea se ejecuta (se sobrescribe, no crece)
$fLatido = Join-Path $dirEstado 'rescate-latido.txt'
try {
    [System.IO.File]::WriteAllText($fLatido, (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), (New-Object System.Text.UTF8Encoding($false)))
} catch { }

function Anotar([string]$msg) {
    $linea = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $msg
    foreach ($f in @($logRescate, $logEventos)) {
        try { [System.IO.File]::AppendAllText($f, $linea + [char]13 + [char]10, $utf8) } catch { }
    }
}

# Aviso al movil por Telegram (API de bots). El token se lee del .env del perfil y
# NUNCA se escribe en el log ni en el mensaje. Si falla, se sigue igual.
$mAlerta   = [string][char]0x26A0   # triangulo de aviso
$mOk       = [string][char]0x2714   # marca de verificacion
$mReinicio = [string][char]0x21BB   # flecha circular
$mStop     = [string][char]0x2716   # aspa

function EnviarTelegram([string]$texto) {
    try {
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
        $envFile = 'C:\Users\anmarui74\AppData\Local\hermes\.env'
        if (-not (Test-Path -LiteralPath $envFile)) { return $null }
        $lineas = @(Get-Content -LiteralPath $envFile -ErrorAction SilentlyContinue)
        $lToken = @($lineas | Where-Object { $_ -match '^TELEGRAM_BOT_TOKEN=' })
        if ($lToken.Count -eq 0) { return $null }
        $token = ($lToken[0] -split '=', 2)[1].Trim().Trim('"').Trim("'")
        if ([string]::IsNullOrWhiteSpace($token)) { return $null }
        $chat = '4322707'
        $lChat = @($lineas | Where-Object { $_ -match '^TELEGRAM_ALLOWED_USERS=' })
        if ($lChat.Count -gt 0) {
            $c = (($lChat[0] -split '=', 2)[1].Trim().Trim('"').Trim("'") -split ',')[0].Trim()
            if (-not [string]::IsNullOrWhiteSpace($c)) { $chat = $c }
        }
        $uri = 'https://api.telegram.org/bot' + $token + '/sendMessage'
        $r = Invoke-RestMethod -Uri $uri -Method Post -TimeoutSec 10 -ErrorAction Stop `
                    -Body @{ chat_id = $chat; text = $texto; disable_web_page_preview = 'true' }
        # Devuelve el message_id: prueba de que Telegram acepto el mensaje. Nunca el token.
        if ($null -ne $r -and $null -ne $r.result) { return [int]$r.result.message_id }
        return 0
    } catch { return $null }
}

function Aviso([string]$texto) {
    if ($Simular) { Anotar ('rescate: [SIMULADO] aviso telegram: ' + $texto); return }
    for ($i = 1; $i -le 2; $i++) {
        $id = EnviarTelegram $texto
        if ($null -ne $id) {
            Anotar ('aviso telegram: enviado (message_id ' + $id + ')')
            return
        }
        Start-Sleep -Seconds 3
    }
    Anotar 'aviso telegram: NO se pudo enviar (sin red o token)'
}

function LeerEstado {
    if (Test-Path -LiteralPath $fEstado) {
        try {
            $e = Get-Content -LiteralPath $fEstado -Raw | ConvertFrom-Json
            if ($null -ne $e -and $null -ne $e.fallos) {
                return [pscustomobject]@{
                    fallos = [int]$e.fallos
                    primer_fallo = [string]$e.primer_fallo
                    ultimo_fallo = [string]$e.ultimo_fallo
                    ultima_accion = [string]$e.ultima_accion
                    ultima_hora = [string]$e.ultima_hora
                    reinicios = [int]$e.reinicios
                    primer_reinicio = [string]$e.primer_reinicio
                }
            }
        } catch { }
    }
    return [pscustomobject]@{ fallos = 0; primer_fallo = ''; ultimo_fallo = ''; ultima_accion = ''; ultima_hora = ''; reinicios = 0; primer_reinicio = '' }
}

function GuardarEstado($e) {
    $t = '{"fallos":' + [int]$e.fallos + ',"primer_fallo":"' + $e.primer_fallo +
         '","ultimo_fallo":"' + $e.ultimo_fallo +
         '","ultima_accion":"' + $e.ultima_accion + '","ultima_hora":"' + $e.ultima_hora +
         '","reinicios":' + [int]$e.reinicios + ',"primer_reinicio":"' + $e.primer_reinicio + '"}'
    try { [System.IO.File]::WriteAllText($fEstado, $t, $utf8) } catch { }
}

# Ejecuta un programa con tope de tiempo. Devuelve @{ ok; salida; segundos }
function EjecutarLimitado([string]$exe, [string[]]$argumentos, [int]$segundos) {
    $o = Join-Path $env:TEMP 'hermes-gpu-out.txt'
    $er = Join-Path $env:TEMP 'hermes-gpu-err.txt'
    Remove-Item -LiteralPath $o, $er -Force -ErrorAction SilentlyContinue
    $t0 = Get-Date
    try {
        $p = Start-Process -FilePath $exe -ArgumentList $argumentos -NoNewWindow -PassThru `
                           -RedirectStandardOutput $o -RedirectStandardError $er
    } catch {
        return @{ ok = $false; salida = 'no se pudo lanzar: ' + $_.Exception.Message; segundos = 0 }
    }
    # Sin tocar Handle, PowerShell 5.1 no rellena ExitCode en el objeto de Start-Process
    $null = $p.Handle
    $acabo = $p.WaitForExit($segundos * 1000)
    if (-not $acabo) {
        try { $p.Kill() } catch { }
        return @{ ok = $false; salida = 'sin respuesta en ' + $segundos + ' s (proceso matado)'; segundos = $segundos }
    }
    $p.Refresh()
    $codigo = $p.ExitCode
    $partes = New-Object System.Collections.Generic.List[string]
    foreach ($f in @($o, $er)) {
        if (Test-Path -LiteralPath $f) {
            $lineas = @(Get-Content -LiteralPath $f -Encoding UTF8 -ErrorAction SilentlyContinue)
            if ($lineas.Count -gt 0) { $partes.Add(([string]::Join(' ', $lineas))) }
        }
    }
    $salida = [string]::Join(' ', $partes)
    $seg = [int]((Get-Date) - $t0).TotalSeconds
    return @{ ok = ($codigo -eq 0); salida = $salida; segundos = $seg }
}

function EstadoNvidia {
    $d = @(Get-PnpDevice -Class Display -ErrorAction SilentlyContinue |
           Where-Object { $_.FriendlyName -match 'NVIDIA' })
    if ($d.Count -eq 0) { return 'DESAPARECIDA' }
    return (($d | ForEach-Object { $_.Status }) -join ',')
}

function IdInstanciaNvidia {
    $d = @(Get-PnpDevice -Class Display -ErrorAction SilentlyContinue |
           Where-Object { $_.FriendlyName -match 'NVIDIA' } | Select-Object -First 1)
    if ($d.Count -eq 0) { return '' }
    return $d[0].InstanceId
}

function HayEventoCaida {
    try {
        $evs = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; StartTime = (Get-Date).AddMinutes(-10) } -ErrorAction SilentlyContinue |
                 Where-Object { $_.ProviderName -eq 'nvlddmkm' -or $_.Id -eq 20003 -or ($_.ProviderName -eq 'Display' -and $_.Id -eq 4101) })
        return ($evs.Count -gt 0)
    } catch { return $false }
}

function ApagadoEnCurso {
    try {
        # Solo cuenta un 109 de ESTA sesión: tras un reinicio el evento del apagado
        # anterior sigue en la ventana de 10 minutos y dejaba al rescate ciego
        # justo en los minutos siguientes al arranque, que es cuando falla la GPU.
        $boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
        $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 109; StartTime = (Get-Date).AddMinutes(-10) } -ErrorAction SilentlyContinue |
                Where-Object { $_.TimeCreated -gt $boot })
        return ($ev.Count -gt 0)
    } catch { return $false }
}

function GpuResponde {
    if ($ForzarFallo) { return $null }
    $r = EjecutarLimitado $nvsmi @('--query-gpu=pstate,pcie.link.gen.current,pcie.link.width.current,power.draw,temperature.gpu','--format=csv,noheader,nounits') 12
    if (-not $r.ok) { return $null }
    if ([string]::IsNullOrWhiteSpace($r.salida)) { return $null }
    # "No devices were found" puede salir con codigo 0: eso NO es una GPU que responde
    if ($r.salida -match 'No devices were found') { return $null }
    if ($r.salida -match 'Unable to determine') { return $null }
    if ($r.salida -notmatch ',') { return $null }
    return $r.salida
}

# ------------------------------------------------------------------ principal

if (-not (Test-Path -LiteralPath $nvsmi)) { exit 0 }

$estado = LeerEstado
$ahora  = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'

if (ApagadoEnCurso) {
    Anotar 'rescate: hay un apagado en curso, no se hace nada'
    exit 0
}

# Modo aviso: manda un mensaje de prueba a Telegram y sale. Sirve para comprobar que
# el movil recibe los avisos sin tener que provocar una caida de la GPU.
if ($Modo -eq 'aviso') {
    $id = EnviarTelegram ('Hermes (Windows): prueba de aviso a Telegram. Si lees esto, los avisos de caida y reinicio de GPU llegaran. Hora: ' + (Get-Date -Format 'dd/MM/yyyy HH:mm:ss') + '.')
    if ($null -ne $id) {
        Anotar ('prueba de aviso: enviado (message_id ' + $id + ')')
    } else {
        Anotar 'prueba de aviso: FALLO'
        exit 1
    }
    # Segundo mensaje: el texto EXACTO del aviso de reinicio, para verlo en el movil tal cual.
    $ejemplo = $mReinicio + ' [EJEMPLO] Hermes (Windows): GPU caida - tarjeta fuera del bus PCIe (GPU is lost). Reinicio ordenado en ' + $CuentaAtras + ' s (' + (Get-Date -Format 'dd/MM/yyyy HH:mm:ss') + '). El equipo volvera solo; si tras 10 minutos sigue en negro, mira el log en D:\HermesSync\diagnostico-gpu\vigia-windows\rescate-gpu.txt.'
    $id2 = EnviarTelegram $ejemplo
    if ($null -ne $id2) {
        Anotar ('prueba de aviso: ejemplo de reinicio enviado (message_id ' + $id2 + ')')
    } else {
        Anotar 'prueba de aviso: FALLO en el ejemplo de reinicio'
        exit 1
    }
    exit 0
}

$resp = GpuResponde

if ($null -ne $resp) {
    # La GPU responde. Si veniamos de fallos, dejarlo escrito y limpiar el contador.
    if ($estado.fallos -gt 0) {
        Anotar ('rescate: la GPU RESPONDE de nuevo tras ' + $estado.fallos + ' fallo(s): ' + $resp)
        $estado.fallos = 0
        $estado.primer_fallo = ''
        $estado.ultima_accion = 'recuperada sola'
        $estado.ultima_hora = $ahora
        GuardarEstado $estado
    }
    if ($Modo -eq 'observar') { Anotar ('observar: GPU responde: ' + $resp) }
    exit 0
}

# Fallo de nvidia-smi
$estado.fallos = [int]$estado.fallos + 1
if ([int]$estado.fallos -eq 1) { $estado.primer_fallo = $ahora }
$estado.ultimo_fallo = $ahora
GuardarEstado $estado
Anotar ('rescate: nvidia-smi sin respuesta (fallo ' + $estado.fallos + ', umbral ' + $FallosNecesarios + ')')

# Aviso temprano: al primer fallo ya se manda algo, para no enterarse cinco minutos
# despues. Solo uno por episodio (cuando el contador pasa de 0 a 1).
if (([int]$estado.fallos -eq 1) -and (-not $Simular)) {
    Aviso ($mAlerta + ' Hermes (Windows): la GPU ha dejado de responder (primero de ' + $FallosNecesarios + ' fallos). Si no vuelve en ' + $MinutosParaConfirmar + ' min, rescate automatico. Hora: ' + $ahora + '.')
    Anotar 'rescate: aviso temprano enviado'
}

if ($Modo -eq 'comprobar') { exit 0 }
if ($Modo -eq 'observar') {
    Anotar ('observar: PnP=' + (EstadoNvidia) + ' evento_caida=' + (HayEventoCaida) + ' -> aqui empezaria el rescate')
    exit 0
}
if ($estado.fallos -lt $FallosNecesarios) { exit 0 }

# Umbral alcanzado: confirmar que es una caida real y no un driver atontado
$pnp = EstadoNvidia
$evt = HayEventoCaida
$minSinRespuesta = 0
if (-not [string]::IsNullOrWhiteSpace([string]$estado.primer_fallo)) {
    try {
        $desde = [datetime]::ParseExact([string]$estado.primer_fallo, 'yyyy-MM-dd HH:mm:ss', $null)
        $minSinRespuesta = [int]((Get-Date) - $desde).TotalMinutes
    } catch { $minSinRespuesta = 0 }
}
Anotar ('rescate: confirmacion -> dispositivo NVIDIA: ' + $pnp + ' / evento de caida reciente: ' + $evt + ' / ' + $minSinRespuesta + ' min sin respuesta')

if (($pnp -eq 'OK') -and (-not $evt) -and ($minSinRespuesta -lt $MinutosParaConfirmar)) {
    Anotar ('rescate: aun sin confirmacion (' + $minSinRespuesta + ' de ' + $MinutosParaConfirmar + ' min sin responder); se reintenta al siguiente minuto')
    exit 0
}

if (($pnp -eq 'OK') -and (-not $evt)) {
    Anotar ('rescate: CONFIRMADA por tiempo (' + $minSinRespuesta + ' min sin responder, PnP enganoso en OK); se actua')
} else {
    Anotar 'rescate: CONFIRMADA por estado del dispositivo o por evento del driver'
}

$estado.primer_fallo = ''
Aviso ($mAlerta + ' Hermes (Windows): la GPU ha dejado de responder (caida del bus). Rescate automatico en marcha; no hay que hacer nada. Dispositivo: ' + $pnp + '. Hora: ' + $ahora + '.')

# 1) reset por software
Anotar 'rescate: paso 1 -> nvidia-smi --gpu-reset'
$gpuPerdida = $false
if ($Simular) {
    Anotar 'rescate: [SIMULADO] no se ejecuta el reset'
    if ($SimularGpuPerdida) {
        $gpuPerdida = $true
        Anotar 'rescate: [SIMULADO] se da la GPU por perdida, para recorrer el camino corto'
    }
} else {
    $r1 = EjecutarLimitado $nvsmi @('--gpu-reset') 45
    Anotar ('rescate: gpu-reset ok=' + $r1.ok + ' (' + $r1.segundos + ' s) ' + $r1.salida)
    # "GPU is lost" / "No devices were found" = la tarjeta ya no esta en el bus PCIe.
    # Reenumerar o reiniciar el dispositivo no la devuelve, y el restart-device sobre una
    # tarjeta ausente acaba en bugcheck 0x113 (13/12/2026: 11 min de pantalla negra).
    if ($r1.salida -match 'GPU is lost|No devices were found|Unable to determine the device handle') {
        $gpuPerdida = $true
    }
}
Start-Sleep -Seconds 10
if ($null -ne (GpuResponde)) {
    Anotar 'rescate: RECUPERADA por gpu-reset (sin reiniciar)'
    $estado.fallos = 0; $estado.primer_fallo = ''; $estado.ultima_accion = 'gpu-reset'; $estado.ultima_hora = $ahora
    GuardarEstado $estado
    Aviso ($mOk + ' Hermes (Windows): GPU recuperada SIN reiniciar (reset por software). Hora: ' + $ahora + '.')
    exit 0
}

if ($gpuPerdida) {
    Anotar 'rescate: la tarjeta no esta en el bus (GPU is lost): se saltan scan-devices y restart-device, que no pueden recuperarla, y se va directo al reinicio'
} else {
# 2) re-enumerar el bus PCIe (funciona aunque el dispositivo haya desaparecido del arbol)
$pnputil = Join-Path $env:SystemRoot 'System32\pnputil.exe'
Anotar 'rescate: paso 2 -> pnputil /scan-devices'
if ($Simular) {
    Anotar 'rescate: [SIMULADO] no se ejecuta el re-escaneo'
} else {
    $r2 = EjecutarLimitado $pnputil @('/scan-devices') 60
    Anotar ('rescate: scan-devices ok=' + $r2.ok + ' (' + $r2.segundos + ' s) ' + $r2.salida)
}
Start-Sleep -Seconds 10
if ($null -ne (GpuResponde)) {
    Anotar 'rescate: RECUPERADA por re-escaneo del bus (sin reiniciar)'
    $estado.fallos = 0; $estado.primer_fallo = ''; $estado.ultima_accion = 'scan-devices'; $estado.ultima_hora = $ahora
    GuardarEstado $estado
    Aviso ($mOk + ' Hermes (Windows): GPU recuperada SIN reiniciar (re-escaneo del bus PCIe). Hora: ' + $ahora + '.')
    exit 0
}

# 2b) si el dispositivo esta presente, reiniciarlo
$inst = IdInstanciaNvidia
if ([string]::IsNullOrWhiteSpace($inst)) {
    Anotar 'rescate: el dispositivo NVIDIA no esta en el arbol tras el re-escaneo; se pasa al reinicio'
} else {
    Anotar ('rescate: paso 2b -> pnputil /restart-device ' + $inst)
    if ($Simular) {
        Anotar 'rescate: [SIMULADO] no se ejecuta restart-device'
    } else {
        $r3 = EjecutarLimitado $pnputil @('/restart-device', $inst) 90
        Anotar ('rescate: restart-device ok=' + $r3.ok + ' (' + $r3.segundos + ' s) ' + $r3.salida)
    }
    Start-Sleep -Seconds 15
    if ($null -ne (GpuResponde)) {
        Anotar 'rescate: RECUPERADA por restart-device (sin reiniciar)'
        $estado.fallos = 0; $estado.primer_fallo = ''; $estado.ultima_accion = 'restart-device'; $estado.ultima_hora = $ahora
        GuardarEstado $estado
        Aviso ($mOk + ' Hermes (Windows): GPU recuperada SIN reiniciar (reinicio del dispositivo PCI). Hora: ' + $ahora + '.')
        exit 0
    }
}

}

# 3) reinicio: nadie esta delante para pulsar nada, asi que tiene que salir solo.
if ($SinReinicio) {
    Anotar 'rescate: la GPU sigue sin responder; reinicio automatico desactivado (SinReinicio)'
    exit 1
}

# Freno antibucle: como maximo 3 reinicios automaticos en 60 minutos.
$ahoraDt = Get-Date
$primer = $null
if (-not [string]::IsNullOrWhiteSpace($estado.primer_reinicio)) {
    try { $primer = [datetime]::ParseExact($estado.primer_reinicio, 'yyyy-MM-dd HH:mm:ss', $null) } catch { $primer = $null }
}
if ($null -eq $primer -or ($ahoraDt - $primer).TotalMinutes -gt 60) {
    $primer = $ahoraDt
    $estado.reinicios = 0
}
if ([int]$estado.reinicios -ge 3) {
    Anotar ('rescate: BUCLE detectado (' + $estado.reinicios + ' reinicios desde ' + $estado.primer_reinicio + '); no se reinicia mas. Hace falta intervencion manual.')
    $estado.ultima_accion = 'bucle: sin reiniciar'; $estado.ultima_hora = $ahora
    GuardarEstado $estado
    Aviso ($mStop + ' Hermes (Windows): 3 reinicios automaticos en una hora por el fallo de GPU. Dejo de reiniciar para no entrar en bucle; hace falta que intervengas tu. Hora: ' + $ahora + '.')
    exit 2
}

$detalle = if ($gpuPerdida) { 'tarjeta fuera del bus PCIe (GPU is lost)' } else { 'sin respuesta tras reset, re-escaneo y reinicio del dispositivo' }
Anotar ('rescate: detalle del fallo -> ' + $detalle)
Anotar ('rescate: la GPU sigue sin responder -> reinicio ORDENADO y FORZADO en ' + $CuentaAtras + ' s (sin nadie delante)')
# El aviso sale SIEMPRE antes de programar el reinicio: si se mandara despues, con la GPU
# muerta y el equipo apagandose el mensaje no llegaria nunca.
Aviso ($mReinicio + ' Hermes (Windows): GPU caida - ' + $detalle + '. Reinicio ordenado en ' + $CuentaAtras + ' s (' + $ahora + '). El equipo volvera solo; si tras 10 minutos sigue en negro, mira el log en D:\HermesSync\diagnostico-gpu\vigia-windows\rescate-gpu.txt.')

if ($Simular) {
    Anotar 'rescate: [SIMULADO] no se programa el reinicio'
    exit 1
}

$shutdown = Join-Path $env:SystemRoot 'System32\shutdown.exe'
$motivo = 'Fallo GPU (caida del bus PCIe): rescate automatico de Hermes'
# /f: cierra las aplicaciones sin esperar respuesta (con la GPU muerta ninguna responde)
& $shutdown /r /f /t $CuentaAtras /c $motivo
Anotar ('rescate: reinicio programado (shutdown /r /f /t ' + $CuentaAtras + ')')
$estado.fallos = 0
$estado.primer_fallo = ''
$estado.reinicios = [int]$estado.reinicios + 1
$estado.primer_reinicio = $primer.ToString('yyyy-MM-dd HH:mm:ss')
$estado.ultima_accion = 'reinicio programado'
$estado.ultima_hora = $ahora
GuardarEstado $estado

# Dejar constancia fuera del equipo (por si el siguiente arranque no llega)
try {
    $destino = 'D:\HermesSync\diagnostico-gpu\vigia-windows'
    New-Item -ItemType Directory -Force -Path $destino | Out-Null
    Copy-Item -LiteralPath $logRescate -Destination (Join-Path $destino 'rescate-gpu.txt') -Force
} catch { }

exit 0
