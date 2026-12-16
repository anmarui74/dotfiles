# verificar-voz-teclas.ps1 - Comprueba los tres ajustes locales de voz y teclas de Hermes:
#   1. Ctrl+C corta la locucion y ademas sigue interrumpiendo el turno.
#   2. Ctrl+Q SOLO corta la locucion.
#   3. Un corte deliberado NO repite el audio (latch en Python + barge del escritorio).
#
# Existe porque el update dejo el arbol limpio sin avisar el 11/12/2026 (v1.0.0 -> v1.0.2):
# el autostash choco en hermes_cli/cli_tui_mixin.py, el recibo dijo outcome success y los
# parches desaparecieron. Ejecutarlo SIEMPRE despues de actualizar.
#
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File .\verificar-voz-teclas.ps1 [-Repo <ruta>] [-Quiet]
# Salida: 0 = todo aplicado y el escritorio compilado con el parche; 1 = falta algo.
#
# ASCII a proposito: PowerShell 5.1 leeria otro juego de caracteres sin BOM.
[CmdletBinding()]
param(
    [string]$Repo = "",
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
if (-not $Repo) { $Repo = Join-Path $env:LOCALAPPDATA 'hermes\hermes-agent' }
if (-not (Test-Path -LiteralPath (Join-Path $Repo 'apps\desktop'))) {
    Write-Host "No encuentro el arbol de Hermes en $Repo" -ForegroundColor Red
    exit 1
}

$fallos = 0
function Ok($m) { if (-not $Quiet) { Write-Host "   [ok] $m" -ForegroundColor Green } }
function Ko($m) { $script:fallos++; Write-Host "   [x]  $m" -ForegroundColor Red }

if (-not $Quiet) { Write-Host "-- Voz y teclas de Hermes ($Repo) --" -ForegroundColor Cyan }

# Devuelve el cuerpo de una funcion de Python (desde su 'def' hasta el siguiente '    def ').
function CuerpoFuncion([string]$texto, [string]$nombre) {
    $i = $texto.IndexOf("def $nombre(")
    if ($i -lt 0) { return $null }
    $resto = $texto.Substring($i)
    $fin = $resto.IndexOf("`n    def ", 1)
    if ($fin -lt 0) { return $resto }
    return $resto.Substring(0, $fin)
}

# --- 1 y 2: handlers de teclas -------------------------------------------------
$cli = Get-Content -LiteralPath (Join-Path $Repo 'hermes_cli\cli_tui_mixin.py') -Raw
$corte = CuerpoFuncion $cli '_tui_cut_tts'
if (-not $corte) {
    Ko 'falta el metodo _tui_cut_tts (Ctrl+C y Ctrl+Q no cortan la locucion)'
} else {
    foreach ($t in @('mark_speech_interrupted', 'stop_playback')) {
        if ($corte -notmatch [regex]::Escape($t)) { Ko "CORTE: _tui_cut_tts no usa $t" }
    }
}

$ctrlC = CuerpoFuncion $cli '_tui_handle_ctrl_c'
if (-not $ctrlC) {
    Ko 'falta _tui_handle_ctrl_c'
} elseif ($ctrlC -notmatch [regex]::Escape('self._tui_cut_tts("Ctrl+C")')) {
    Ko 'CTRL_C: no corta la locucion'
} elseif ($ctrlC -notmatch 'request_hard_interrupt') {
    Ko 'CTRL_C: ha perdido la interrupcion del turno'
} else {
    Ok 'Ctrl+C corta la locucion y sigue interrumpiendo el turno'
}

$ctrlQ = CuerpoFuncion $cli '_tui_handle_ctrl_q'
if (-not $ctrlQ) {
    Ko 'falta _tui_handle_ctrl_q'
} elseif ($ctrlQ -notmatch [regex]::Escape('self._tui_cut_tts("Ctrl+Q")')) {
    Ko 'CTRL_Q: no corta la locucion'
} elseif ($ctrlQ -match 'request_hard_interrupt') {
    Ko 'CTRL_Q: vuelve a interrumpir el turno (debe ser solo mute)'
} else {
    Ok 'Ctrl+Q solo corta la locucion'
}

# --- 3a: latch antirrepeticion en Python ---------------------------------------
$mode = Get-Content -LiteralPath (Join-Path $Repo 'speech\voice\mode.py') -Raw
if ($mode -notmatch '_playback_interrupted\s*=\s*threading\.Event\(\)') {
    Ko 'Python: falta el latch _playback_interrupted (un corte puede releer la frase)'
} else {
    $stop = CuerpoFuncion $mode 'stop_playback'
    if (-not $stop -or $stop -notmatch '_playback_interrupted\.set\(\)') {
        Ko 'Python: el latch existe pero stop_playback no lo activa'
    } else {
        Ok 'Python: corte con latch (stop_playback no reintenta el reproductor)'
    }
}

# --- 3b: barge del escritorio --------------------------------------------------
# v1.0.3 movio openClientDirectSpeechSession de voice-playback.ts a
# voice-direct-speech.ts: se busca la funcion en los dos, en ese orden.
$tsPath = $null
$ts = $null
foreach ($cand in @((Join-Path $Repo 'apps\desktop\src\lib\voice-direct-speech.ts'),
                    (Join-Path $Repo 'apps\desktop\src\lib\voice-playback.ts'))) {
    if (Test-Path -LiteralPath $cand) {
        $t = Get-Content -LiteralPath $cand -Raw
        if ($t.IndexOf('function openClientDirectSpeechSession') -ge 0) { $tsPath = $cand; $ts = $t; break }
    }
}
if (-not $tsPath) {
    Ko 'Escritorio: no encuentro openClientDirectSpeechSession (ni en voice-direct-speech.ts ni en voice-playback.ts)'
} else {
    $i = $ts.IndexOf('function openClientDirectSpeechSession')
    $bloque = $ts.Substring($i)
    $fin = $bloque.IndexOf("`nfunction ", 1)
    if ($fin -gt 0) { $bloque = $bloque.Substring(0, $fin) }
    if ($bloque -match [regex]::Escape("const stop = () => settle('done')")) {
        Ok "Escritorio: un corte devuelve 'done' (no relee la respuesta entera) en $(Split-Path -Leaf $tsPath)"
    } else {
        Ko "Escritorio: el stop de la sesion directa puede devolver 'fallback'"
    }

    $testPath = Join-Path $Repo 'apps\desktop\src\lib\voice-playback.test.ts'
    if (-not (Test-Path -LiteralPath $testPath) -or
        (Get-Content -LiteralPath $testPath -Raw) -notmatch 'resolves\.toBe\(true\)') {
        Ko 'Escritorio: el test del barge no esta adaptado'
    } else {
        Ok 'Escritorio: el test del barge espera true'
    }

    # El bundle servido debe llevar el parche, no solo ser mas nuevo.
    # Hasta 1.0.2 el minificado era: settle=()=>void 0, stop=()=>settle(`done`).
    # En 1.0.3 el minificado es: X=t.track(()=>v(`done`))  (sin parche: v(p?`done`:`fallback`)).
    $buenoViejo = '(\w+)\s*=\s*\(\s*\)\s*=>\s*void 0\s*,\s*\w+\s*=\s*\(\s*\)\s*=>\s*\1\(\s*`done`\s*\)'
    $maloViejo  = '(\w+)\s*=\s*\(\s*\)\s*=>\s*void 0\s*,\s*\w+\s*=\s*\(\s*\)\s*=>\s*\1\(\s*\w+\s*\?\s*`done`\s*:\s*`fallback`\s*\)'
    $buenoNuevo = '=\s*\w+\.track\(\s*\(\)\s*=>\s*\w+\(\s*`done`\s*\)\s*\)'
    $maloNuevo  = '=\s*\w+\.track\(\s*\(\)\s*=>\s*\w+\(\s*\w+\s*\?\s*`done`\s*:\s*`fallback`\s*\)\s*\)'
    $rutasBundle = @((Join-Path $Repo 'apps\desktop\dist\assets'),
                     (Join-Path $Repo 'apps\desktop\release\win-unpacked\resources\app.asar.unpacked\dist\assets'))
    $bundles = @()
    foreach ($rb in $rutasBundle) {
        $bundles += @(Get-ChildItem -LiteralPath $rb -Filter 'main-*.js' -ErrorAction SilentlyContinue)
    }
    if ($bundles.Count -eq 0) {
        Ko 'Escritorio: no hay bundle compilado (dist\assets\main-*.js)'
    } else {
        foreach ($b in $bundles) {
            $etiqueta = $b.FullName.Substring($Repo.Length).TrimStart('\')
            $s = Get-Content -LiteralPath $b.FullName -Raw
            $nb = ([regex]::Matches($s, $buenoViejo)).Count
            $nm = ([regex]::Matches($s, $maloViejo)).Count
            $nbN = ([regex]::Matches($s, $buenoNuevo)).Count
            $nmN = ([regex]::Matches($s, $maloNuevo)).Count
            if (($nb -ge 2 -and $nm -eq 0) -or ($nbN -ge 1 -and $nmN -eq 0)) {
                Ok "bundle ${etiqueta}: el stop de la sesion directa devuelve 'done'"
            } else {
                Ko "bundle ${etiqueta} SIN el parche del barge (buenos=$nb/$nbN, malos=$nm/$nmN): rebuild pendiente"
            }
            if ($b.LastWriteTime -lt (Get-Item -LiteralPath $tsPath).LastWriteTime) {
                Ko "Escritorio: el bundle ${etiqueta} es MAS VIEJO que el fuente parcheado: rebuild pendiente"
            }
        }
    }
}

# --- Resultado -----------------------------------------------------------------
if ($fallos -eq 0) {
    if (-not $Quiet) { Write-Host '-- Resultado: parches de voz y teclas OK --' -ForegroundColor Green }
    exit 0
}
Write-Host "-- Resultado: $fallos comprobacion(es) FALLIDA(S) --" -ForegroundColor Red
exit 1
