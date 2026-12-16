# hermes-auditoria-manual.ps1 — Contrasta AGENTS-WIN.md con la configuración viva del equipo Windows.
#
# Gemelo de ~/Config/hermes/hermes-auditoria-manual.py: inventario del esquema, tareas programadas,
# alias de modelo, voz, plugins, skills propias, hooks, cron, parche del CLI, rutas citadas,
# documentos\, copias (canónica, réplica de Linux y publicada), espejo de Obsidian y último ZIP.
#
# Uso:    powershell -NoProfile -ExecutionPolicy Bypass -File hermes-auditoria-manual.ps1 [-Json] [-SinEspejo]
# Salida: 0 = sin desfases · 1 = hay desfases · 2 = error de entorno
#
# -SinEspejo omite la comprobacion del espejo de Obsidian (§13): lo usa backup-completo-win.ps1
# para auditar ANTES de refrescar el vault, y que un manual corregido no muera en un deadlock
# («nota del vault desfasada» -> nunca se espeja) ni se publique sin validar (14/12/2026).
#
# IMPORTANTE: guardar este fichero en UTF-8 **con BOM**. PowerShell 5.1 lo lee en ANSI si no lo
# lleva y los emojis de las rutas del vault rompen el parser.

param(
    [switch]$Json,
    [switch]$SinEspejo
)

$ErrorActionPreference = 'Continue'
$Base = Split-Path -Parent $MyInvocation.MyCommand.Path
$HermesHome = if ($env:HERMES_HOME) { $env:HERMES_HOME } else { Join-Path $env:LOCALAPPDATA 'hermes' }
$Vault = Join-Path $env:USERPROFILE 'MEGA\Obsidian\armarui74\Hermes-win'
$Manual = Join-Path $Base 'AGENTS-WIN.md'
$Inventario = Join-Path $Base 'SISTEMA-WINDOWS.md'

if (-not (Test-Path -LiteralPath $Manual)) {
    Write-Output "ERROR: no encuentro el manual: $Manual"
    exit 2
}
$Man = Get-Content -LiteralPath $Manual -Raw -Encoding UTF8

$script:ok = 0
$script:fallos = New-Object System.Collections.ArrayList
$script:avisos = New-Object System.Collections.ArrayList

function Check($cond, $msg) {
    if ($cond) { $script:ok++ } else { [void]$script:fallos.Add($msg) }
}
function Aviso($msg) { [void]$script:avisos.Add($msg) }

# El manual abrevia listas ("backup-hermes.{ps1,cmd}") y usa patrones ("informe-instalacion-*.txt")
function Citado($nombre) {
    if ($Man.Contains($nombre)) { return $true }
    # Un commit (7-40 hex) se cita literal o no se cita: con comodines daba falsos positivos
    # (pasó el 13/12/2026: commit-parche.txt decia 0d1146454c, el manual ae2a81ccc0 y la
    # auditoria decia "sin desfases").
    if ($nombre -match '^[0-9a-fA-F]{7,40}$') { return $false }
    foreach ($abrev in [regex]::Matches($Man, '[\w./\\-]*\{[^{}]+\}[\w./\\-]*')) {
        $t = $abrev.Value
        $pre = $t.Substring(0, $t.IndexOf('{'))
        $resto = $t.Substring($t.IndexOf('{') + 1)
        $cuerpo = $resto.Substring(0, $resto.IndexOf('}'))
        $suf = $resto.Substring($resto.IndexOf('}') + 1)
        foreach ($p in $cuerpo.Split(',')) {
            if (($pre + $p.Trim() + $suf) -eq $nombre) { return $true }
        }
    }
    foreach ($pat in [regex]::Matches($Man, '[\w.-]*\*[\w.-]*')) {
        $t = $pat.Value
        # Las negritas de markdown (**texto**) generan patrones que se convierten en '^.*$'
        # y daban por citado cualquier nombre. Solo valen los que llevan letras o digitos.
        if ($t -notmatch '\w') { continue }
        $rx = '^' + [regex]::Escape($t).Replace('\*', '.*') + '$'
        try { if ($nombre -match $rx) { return $true } } catch { }
    }
    return $false
}

# Para tokens que importan (version, commit, etiquetas, versiones de Python/Node): el valor tiene
# que aparecer LITERAL y COMPLETO, con frontera a los lados. Citado() casa por subcadena y daria
# por citado 'v1.0.3' cuando el manual dice 'v1.0.30' (misma leccion que el bloque 11 de Linux).
function Literal($token, [string]$texto = '') {
    if (-not $token) { return $false }
    if ([string]::IsNullOrEmpty($texto)) { $texto = $Man }
    return [regex]::IsMatch($texto, '(?<![0-9A-Za-z._-])' + [regex]::Escape([string]$token) + '(?![0-9A-Za-z._-])')
}

# Letras reales (se localizan por marca, no por letra fija)
$seagate = $null
$linuxDisk = $null
foreach ($l in [char[]]'DEFGHIJKLMNOPQRSTUVWXYZ') {
    if (-not $seagate   -and (Test-Path -LiteralPath "${l}:\HermesSync\.hermes-sync")) { $seagate = "${l}:" }
    if (-not $linuxDisk -and (Test-Path -LiteralPath "${l}:\@home\antonio\.hermes")) { $linuxDisk = "${l}:" }
}

# ─── 1. Inventario: lo que hay en el esquema está citado en el manual ───
$Ignorar = @('AGENTS-WIN.md', 'SISTEMA-WINDOWS.md', 'documentos', 'backups', 'sesion-hermes',
             'sync.log', 'commit-parche.txt')
foreach ($f in (Get-ChildItem -LiteralPath $Base -Force | Sort-Object Name)) {
    $n = $f.Name
    if ($Ignorar -contains $n -or $n.StartsWith('.') -or $n -like '*.log' -or $n -like '*.bak-*') { continue }
    Check (Citado $n) "pieza del esquema sin documentar en el manual: $n"
}
foreach ($d in @('documentos', 'parches')) {
    Check (Test-Path -LiteralPath (Join-Path $Base $d)) "falta la carpeta $d\ del esquema"
}
Check ((Get-ChildItem -LiteralPath (Join-Path $Base 'documentos') -File).Count -ge 3) 'documentos\ debería tener los 3 markdown de configuración'

# ─── 2. Tareas programadas ───
foreach ($t in @('HermesBackup-Win', 'HermesBackup-Diario', 'HermesSync-Publicar')) {
    $tk = Get-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue
    Check ($null -ne $tk) "la tarea $t no existe (¿registrar-tareas.ps1?)"
    Check (Citado $t) "tarea no citada en el manual: $t"
    if ($tk) {
        $i = $tk | Get-ScheduledTaskInfo
        if ($i.LastTaskResult -notin @(0, 267009)) {
            Aviso "la tarea $t terminó con resultado $($i.LastTaskResult) en su última pasada ($($i.LastRunTime))"
        } elseif ($i.LastTaskResult -eq 267009) {
            Write-Output "     (la tarea $t está en ejecución ahora mismo: 0x00041301)"
        }
    }
}

# ─── 3. Alias de modelo y modelo por defecto ───
$cfg = Join-Path $HermesHome 'config.yaml'
$aliases = @{}
if (Test-Path -LiteralPath $cfg) {
    $texto = Get-Content -LiteralPath $cfg -Raw -Encoding UTF8
    $enAlias = $false
    foreach ($linea in ($texto -split "`n")) {
        if ($linea -match '^  aliases:\s*$') { $enAlias = $true; continue }
        if ($enAlias) {
            if ($linea -match '^    ([a-z0-9-]+):\s*(\S+)\s*$') { $aliases[$Matches[1]] = $Matches[2] }
            elseif ($linea -match '^  \S') { $enAlias = $false }
        }
    }
    $def = [regex]::Match($texto, '(?m)^  default:\s*"?([^"\r\n]+)"?').Groups[1].Value.Trim()
    $prov = [regex]::Match($texto, '(?m)^  provider:\s*"?([^"\r\n]+)"?').Groups[1].Value.Trim()
    if ($def) { Check (Citado $def) "model.default ($def) no citado en el manual" }
    if ($prov) { Check (Citado $prov) "model.provider ($prov) no citado en el manual" }
} else {
    Aviso "no encuentro $cfg"
}
$tabla = @{}
foreach ($r in [regex]::Matches($Man, '(?m)^\|\s*`([a-z0-9-]+)`\s*\|\s*`([^`]+)`')) {
    $tabla[$r.Groups[1].Value] = $r.Groups[2].Value
}
if ($aliases.Count -gt 0) {
    Check ($aliases.Count -eq $tabla.Count) "alias: manual $($tabla.Count) vs config $($aliases.Count)"
    foreach ($k in $aliases.Keys) {
        Check ($tabla[$k] -eq $aliases[$k]) "alias ${k}: manual=$($tabla[$k]) config=$($aliases[$k])"
    }
} else {
    Aviso 'no pude leer model.aliases de config.yaml'
}

# ─── 4. Voz (TTS/STT por comando) ───
if (Test-Path -LiteralPath $cfg) {
    $t2 = Get-Content -LiteralPath $cfg -Raw -Encoding UTF8
    $tts = [regex]::Match($t2, '(?m)^tts:[\s\S]*?\n\s+provider:\s*"?(\w+)"?').Groups[1].Value
    $stt = [regex]::Match($t2, '(?m)^stt:[\s\S]*?\n\s+provider:\s*"?(\w+)"?').Groups[1].Value
    if ($tts) { Check (Citado $tts) "proveedor TTS ($tts) no citado" }
    if ($stt) { Check (Citado $stt) "proveedor STT ($stt) no citado" }
    foreach ($s in @('hermes-kokoro-tts.py', 'hermes-whisper-stt.py')) {
        Check (Test-Path -LiteralPath (Join-Path $env:USERPROFILE ".local\bin\$s")) "falta el script de voz $s en .local\bin"
        Check (Citado $s) "script de voz no citado en el manual: $s"
    }
} else {
    Aviso 'sin config.yaml: no se comprueba la voz'
}

# ─── 5. Plugins ───
# Recuento y nombre de cada carpeta (paridad con el bloque 11 de Linux, 14/12/2026): antes solo se
# miraba que cada nombre apareciera en algun sitio y tres plugins sin documentar pasaban por citados.
$plug = Join-Path $HermesHome 'plugins'
if (Test-Path -LiteralPath $plug) {
    $dirsPlug = @(Get-ChildItem -LiteralPath $plug -Directory | Where-Object { -not $_.Name.StartsWith('.') } | Sort-Object Name)
    Check ($Man.Contains("$($dirsPlug.Count) plugins instalados")) "plugins: falta en el manual el recuento exacto «$($dirsPlug.Count) plugins instalados»"
    foreach ($d in $dirsPlug) {
        Check (Citado $d.Name) "plugin no citado en el manual: $($d.Name)"
    }
    if (Test-Path -LiteralPath $cfg) {
        $bloquePlug = ''
        $mplug = [regex]::Match((Get-Content -LiteralPath $cfg -Raw -Encoding UTF8), '(?ms)^plugins:\s*\n(.*?)^(?=[A-Za-z])')
        if ($mplug.Success) { $bloquePlug = $mplug.Groups[1].Value }
        $mdis = [regex]::Match($bloquePlug, '(?ms)^\s+disabled:\s*\n((?:\s+-\s+\S+\s*\n?)+)')
        if ($mdis.Success) {
            foreach ($m in [regex]::Matches($mdis.Groups[1].Value, '-\s+(\S+)')) {
                $nomDis = $m.Groups[1].Value
                $filaDis = @(($Man -split "`n") | Where-Object { $_.Contains($nomDis) -and $_ -match 'deshabilitad' })
                Check ($filaDis.Count -ge 1) "plugin deshabilitado sin su estado en el manual: $nomDis"
            }
        }
    }
}

# ─── 6. Skills propias ───
$sk = Join-Path $HermesHome 'skills\autonomous-ai-agents'
if (Test-Path -LiteralPath $sk) {
    foreach ($d in (Get-ChildItem -LiteralPath $sk -Directory |
                    Where-Object { $_.Name -like 'hermes-*' -or $_.Name -eq 'modelos-locales-dimensionado' })) {
        Check (Citado $d.Name) "skill propia no citada en el manual: $($d.Name)"
    }
}

# ─── 7. Hooks ───
$hk = Join-Path $HermesHome 'hooks'
if (Test-Path -LiteralPath $hk) {
    foreach ($d in (Get-ChildItem -LiteralPath $hk -Directory)) {
        Check (Citado $d.Name) "hook no citado en el manual: $($d.Name)"
    }
}
$al = Join-Path $HermesHome 'shell-hooks-allowlist.json'
if (Test-Path -LiteralPath $al) {
    foreach ($r in [regex]::Matches((Get-Content -LiteralPath $al -Raw), '"command":\s*"([^"]+)"')) {
        Check (Citado (Split-Path $r.Groups[1].Value -Leaf)) "hook de shell no citado: $($r.Groups[1].Value)"
    }
}

# ─── 8. Cron ───
# Recuento documentado y nombre de cada trabajo, deshabilitados incluidos (paridad con Linux,
# 14/12/2026): antes bastaba con que el nombre casara en cualquier parte del manual.
$jobs = Join-Path $HermesHome 'cron\jobs.json'
if (Test-Path -LiteralPath $jobs) {
    $jj = $null
    try { $jj = Get-Content -LiteralPath $jobs -Raw -Encoding UTF8 | ConvertFrom-Json }
    catch { Aviso "cron/jobs.json ilegible: $_" }
    if ($jj) {
        $listaCron = @($jj.jobs)
        $activosCron = @($listaCron | Where-Object { $_.enabled }).Count
        $fraseCron = "$($listaCron.Count) trabajos de cron ($activosCron activos)"
        Check ($Man.Contains($fraseCron)) "cron: falta en el manual el recuento exacto «$fraseCron»"
        foreach ($jb in $listaCron) {
            $nomCron = [string]$jb.name
            Check ($Man.Contains($nomCron)) "trabajo de cron no citado en el manual: $nomCron"
            if ($jb.id) { Check ($Man.Contains([string]$jb.id)) "id de cron no citado en el manual: $($jb.id)" }
            if (-not $jb.enabled) {
                $filaCron = @(($Man -split "`n") | Where-Object { $_.Contains($nomCron) -and $_ -match 'deshabilitad' })
                Check ($filaCron.Count -ge 1) "trabajo de cron deshabilitado sin su estado en el manual: $nomCron"
            }
        }
    }
} else {
    Aviso 'no encuentro cron\jobs.json: no se comprueba el cron'
}

# ─── 9. Parche local del CLI ───
$cp = Join-Path $Base 'commit-parche.txt'
if (Test-Path -LiteralPath $cp) {
    $commit = (Get-Content -LiteralPath $cp -Raw).Trim()
    Check ($commit -ne '') 'commit-parche.txt está vacío'
    Check (Citado $commit) "commit del parche ($commit) no citado en el manual"
    $parcheHist = if ($seagate) { Join-Path "$seagate\HermesSync\windows\parches" "ctrl-q-$commit.patch" } else { Join-Path $Base "parches\ctrl-q-$commit.patch" }
    Check (Test-Path -LiteralPath $parcheHist) "no encuentro el parche histórico del commit $commit"
}
$parcheVivo = if ($seagate) { Join-Path "$seagate\HermesSync\windows\parches" 'ctrl-q-corta-audio.patch' } else { '' }
if ($parcheVivo -and (Test-Path -LiteralPath $parcheVivo)) {
    Check (Citado 'ctrl-q-corta-audio.patch') 'el parche vivo no está citado en el manual'
} else {
    Aviso 'no encuentro el parche vivo (¿está el disco compartido montado?)'
}

# ─── 10. Ficheros del esquema y rutas citadas ───
foreach ($f in @('backup-hermes.ps1', 'sync-hermes.ps1', 'check-setup-win.ps1', 'restaurar-hermes.ps1',
                 'bootstrap-hermes.ps1', 'instalar-desde-cero.ps1', 'registrar-tareas.ps1',
                 'lanzar-oculto.vbs', 'backup-tarea.cmd', 'hook-backup-hermes.sh',
                 'SISTEMA-WINDOWS.md', 'AGENTS-WIN.md', 'hermes-auditoria-manual.ps1')) {
    Check (Test-Path -LiteralPath (Join-Path $Base $f)) "falta en el esquema: $f"
}
foreach ($m in [regex]::Matches($Man, 'D:\\Linux\\Config\\Hermes-Win\\([A-Za-z0-9_.\-]+\.(ps1|cmd|sh|md|txt|vbs))')) {
    Check (Test-Path -LiteralPath (Join-Path $Base $m.Groups[1].Value)) "el manual cita algo que no existe: $($m.Value)"
}
Check (-not ($Man -match 'X:\\Linux')) 'el manual vuelve a usar X:\Linux (letra inexistente; usa D: o la marca)'
if ($linuxDisk) {
    # La letra cambia entre arranques (F:, D:, Z:): el manual cita la home con la letra entre
    # corchetes (<F:>) y el literal @home, que es lo estable.
    Check ($Man.Contains('@home')) 'el manual no cita la home de Linux (@home)'
    Check (Citado $linuxDisk) "el disco de Linux ($linuxDisk) no está citado en el manual"
}
else { Aviso 'no encuentro el disco de Linux (WinBtrfs) montado' }
Check ($null -ne $seagate) 'no encuentro la carpeta compartida (SEAGATE) por su marca .hermes-sync'
if ($seagate) { Check ($seagate -eq 'D:') "la letra del SEAGATE es $seagate y el manual dice D:" }

# ─── 11. documentos\ fiel a sus orígenes ───
foreach ($par in @(@('AGENTS-WIN.md', $Manual), @('SISTEMA-WINDOWS.md', $Inventario),
                   @('SOUL.md', (Join-Path $HermesHome 'SOUL.md')))) {
    $copia = Join-Path (Join-Path $Base 'documentos') $par[0]
    if (-not (Test-Path -LiteralPath $copia)) { Aviso "documentos\$($par[0]) ausente"; continue }
    Check ((Get-FileHash -LiteralPath $copia).Hash -eq (Get-FileHash -LiteralPath $par[1]).Hash) `
        "documentos\$($par[0]) desfasado respecto a su original"
}

# ─── 12. Copias del manual (canónica, réplica de Linux y publicada) ───
$copias = @(
    @{ Ruta = (Join-Path $Base 'sesion-hermes\AGENTS-WIN.md');          Origen = $Manual },
    @{ Ruta = (Join-Path $Base 'sesion-hermes\SISTEMA-WINDOWS.md');     Origen = $Inventario },
    @{ Ruta = 'F:\@home\antonio\Config\Hermes-Win\AGENTS-WIN.md';       Origen = $Manual },
    @{ Ruta = 'F:\@home\antonio\Config\Hermes-Win\SISTEMA-WINDOWS.md';  Origen = $Inventario }
)
if ($seagate) {
    $copias += @{ Ruta = (Join-Path "$seagate\HermesSync\windows\esquema-windows" 'AGENTS-WIN.md');      Origen = $Manual }
    $copias += @{ Ruta = (Join-Path "$seagate\HermesSync\windows\esquema-windows" 'SISTEMA-WINDOWS.md'); Origen = $Inventario }
}
foreach ($c in $copias) {
    if (Test-Path -LiteralPath $c.Ruta) {
        Check ((Get-FileHash -LiteralPath $c.Ruta).Hash -eq (Get-FileHash -LiteralPath $c.Origen).Hash) `
            "copia desfasada: $($c.Ruta)"
    } else {
        Aviso "copia ausente: $($c.Ruta)"
    }
}

# ─── 13. Espejo de Obsidian (carpeta Hermes-win) ───
if ($SinEspejo) {
    Write-Output '     (espejo de Obsidian omitido: -SinEspejo)'
} elseif (Test-Path -LiteralPath $Vault) {
    foreach ($par in @(@($Manual, '💻 Manual de Hermes en Windows — AGENTS-WIN.md'),
                       @($Inventario, '💻 Sistema — Inventario del equipo en Windows · SISTEMA-WINDOWS.md'))) {
        $nota = Join-Path $Vault $par[1]
        if (-not (Test-Path -LiteralPath $nota)) { Aviso "nota del espejo ausente: $($par[1])"; continue }
        $a = ((Get-Content -LiteralPath $par[0] -Raw -Encoding UTF8) -split "`n") | ForEach-Object { $_.TrimEnd("`r") }
        $b = ((Get-Content -LiteralPath $nota    -Raw -Encoding UTF8) -split "`n") | ForEach-Object { $_.TrimEnd("`r") }
        $i = 0
        while ($i -lt $b.Count -and $b[$i].Trim() -eq '') { $i++ }
        Check (($a -join "`n") -eq (($b[$i..($b.Count - 1)]) -join "`n")) "nota del vault desfasada: $($par[1])"
    }
    $indice = Join-Path $Vault '💻 README.md'
    if (Test-Path -LiteralPath $indice) {
        $malos = @()
        foreach ($m in [regex]::Matches((Get-Content -LiteralPath $indice -Raw -Encoding UTF8), '\]\(([^)]+)\)')) {
            $p = [uri]::UnescapeDataString($m.Groups[1].Value)
            if ($p.StartsWith('http') -or $p.StartsWith('#')) { continue }
            $t = if ($p.EndsWith('.md')) { $p } else { "$p.md" }
            if (-not (Test-Path -LiteralPath (Join-Path $Vault $t))) { $malos += $p }
        }
        Check ($malos.Count -eq 0) "enlaces rotos en el índice del vault: $($malos -join ', ')"
    } else {
        Aviso 'no encuentro el índice del vault en Hermes-win'
    }
} else {
    Aviso "espejo de Obsidian no comprobado (no existe $Vault)"
}

# ─── 14. Frontera de credenciales en la copia saneada ───
$dot = 'D:\Linux\Documentos\dotfiles\hermes-win'
if (Test-Path -LiteralPath $dot) {
    foreach ($prohibido in @('.env', 'auth.json')) {
        Check (-not (Test-Path -LiteralPath (Join-Path $dot $prohibido))) "credencial en la copia saneada: $prohibido"
    }
    $patrones = '(nvapi-|oc_sk_)[A-Za-z0-9_-]{15,}|(^|[^A-Za-z0-9])sk-[A-Za-z0-9]{25,}|API_KEY=[A-Za-z0-9_-]{15,}|BEGIN [A-Z ]*PRIVATE KEY'
    $fugas = @(Get-ChildItem -LiteralPath $dot -Recurse -File |
               Where-Object { $_.Extension -in @('.md', '.ps1', '.cmd', '.sh', '.json', '.yaml', '.txt', '.vbs') } |
               Where-Object { (Get-Content -LiteralPath $_.FullName -Raw) -match $patrones })
    Check ($fugas.Count -eq 0) "claves detectadas en la copia saneada: $($fugas.Name -join ', ')"
} else {
    Aviso "no encuentro la copia saneada de dotfiles ($dot)"
}

# ─── 15. El último ZIP no es anterior a la última edición del manual ───
$zips = @(Get-ChildItem -LiteralPath (Join-Path $Base 'backups') -Filter 'hermes-win-backup-*.zip' |
          Sort-Object LastWriteTime)
if ($zips.Count -gt 0) {
    Check ($zips[-1].LastWriteTime -gt (Get-Item -LiteralPath $Manual).LastWriteTime) `
        'el último ZIP es anterior a la última edición del manual (¿backup pendiente?)'
} else {
    Aviso 'sin ZIPs en backups\'
}

# ─── 16. Datos vivos frente a lo que dicen el manual y el inventario ───
# Nació del fallo del 13/12/2026: el manual decía v0.23.5 y el equipo iba por v1.0.3, y la
# auditoría daba "sin desfases" porque solo comprobaba que lo que hay estuviera citado.
$Inv = if (Test-Path -LiteralPath $Inventario) { Get-Content -LiteralPath $Inventario -Raw -Encoding UTF8 } else { '' }
$repo = Join-Path $HermesHome 'hermes-agent'
$head = ''
if (Test-Path -LiteralPath (Join-Path $repo '.git')) {
    try { $head = ((& git -C $repo rev-parse --short HEAD 2>$null) | Out-String).Trim() } catch { }
    if (-not $head) { Aviso 'no pude leer el HEAD del repo de Hermes' }
} else {
    Aviso "no encuentro el repo de Hermes en $repo"
}

# Version y commit instalados (hermes --version) frente a lo que cita el manual, LITERALES.
$hv = ''
try { $hv = ((& (Join-Path $HermesHome 'bin\hermes.exe') --version 2>$null) | Out-String) } catch { }
# Los separadores «·» llegan del ejecutable en la pagina de codigos de consola (se ve como U+252C):
# se sacan la version y el commit con dos patrones de solo ASCII, sin depender de ellos.
$mver = [regex]::Match($hv, 'Hermes Agent\s+(v[0-9.]+)')
$mcom = [regex]::Match($hv, 'local\s+([0-9a-f]{7,40})')
if ($mver.Success -and $mcom.Success) {
    $vtag = $mver.Groups[1].Value
    $vcommit = $mcom.Groups[1].Value
    Check (Literal $vtag $Man) "la version instalada ($vtag) no esta citada literalmente en el manual"
    # El manual cita el commit corto (10 hex) y hermes --version da 12: se exige el corto literal
    # y que el instalado empiece por el; el largo no se exige porque el manual no lo lleva.
    if ($head) {
        Check (Literal $head $Man) "el commit instalado (commit $head) no esta citado literalmente en el manual"
        Check ($vcommit.StartsWith($head)) "el commit del clon ($head) no coincide con el commit instalado ($vcommit)"
    } else {
        Check (Literal $vcommit $Man) "el commit instalado ($vcommit) no esta citado literalmente en el manual"
    }
} else {
    Aviso 'no pude leer hermes --version (¿exe del instalador fuera de su sitio?)'
}
if ($head) {
    $tag = ''
    try { $tag = ((& git -C $repo describe --tags --abbrev=0 2>$null) | Out-String).Trim() } catch { }
    if ($tag) { Check (Literal $tag $Man) "la etiqueta instalada ($tag) no esta citada literalmente en el manual" }
}

# Node: hay dos y que uno salga en el PATH depende de quien lance la auditoria (la tarea
# programada ve el del sistema, 24.x; el runtime de Hermes antepone su tools\node-26.x). Se
# exige que AMBOS esten citados en el inventario y se comprueba el del PATH, sea cual sea.
$node = ''
try { $node = ((& node --version 2>$null) | Out-String).Trim().TrimStart('v') } catch { }
if ($node) { Check (Literal $node $Inv) "Node del PATH ($node) no aparece citado literalmente en el inventario" }
$nodeTools = ''
try {
    # La carpeta mas nueva por VERSION numerica, no por nombre (node-26.7.0 ordena antes que
    # node-26.12.1 como cadena y se elegia la vieja: 26.12.1 es la que Hermes usa).
    $dirNode = @(Get-ChildItem -LiteralPath (Join-Path $HermesHome 'tools') -Directory -Filter 'node-*' -ErrorAction SilentlyContinue |
                 Where-Object { $_.Name -match '^node-(\d+\.\d+\.\d+)-' } |
                 Sort-Object { [version](($_.Name -split '-')[1]) } -Descending | Select-Object -First 1)
    if ($dirNode.Count -gt 0) {
        $exeNode = Join-Path $dirNode[0].FullName 'node.exe'
        if (Test-Path -LiteralPath $exeNode) { $nodeTools = ((& $exeNode --version 2>$null) | Out-String).Trim().TrimStart('v') }
    }
} catch { }
if ($nodeTools) { Check (Literal $nodeTools $Inv) "Node de Hermes (tools, $nodeTools) no aparece citado literalmente en el inventario" }
else { Aviso 'no pude leer el Node de %LOCALAPPDATA%\hermes\tools (node-*)' }

$py = ''
$mpy = [regex]::Match($hv, 'Python:\s*([0-9]+\.[0-9]+\.[0-9]+)')
if ($mpy.Success) { $py = $mpy.Groups[1].Value }
if ($py) { Check (Literal $py $Inv) "Python del instalador ($py) no aparece literal en el inventario" }
else { Aviso 'no pude leer la version de Python de Hermes' }

foreach ($mf in @(@{ f = 'memories\MEMORY.md'; n = 'MEMORY.md' }, @{ f = 'memories\USER.md'; n = 'USER.md' })) {
    $p = Join-Path $HermesHome $mf.f
    if ((Test-Path -LiteralPath $p) -and $Inv) {
        $tam = (Get-Item -LiteralPath $p).Length
        $esp = $tam.ToString('N0').Replace(',', '.')
        if (-not $Inv.Contains("$esp B")) {
            Aviso "memoria $($mf.n): el inventario no dice los $tam B reales (dice otra cifra)"
        }
    }
}

# ─── Informe ───
if ($Json) {
    @{ ok = $script:ok; fallos = $script:fallos; avisos = $script:avisos } | ConvertTo-Json -Depth 3
} else {
    foreach ($a in $script:avisos) { Write-Output "   AVISO  $a" }
    if ($script:fallos.Count -gt 0) {
        Write-Output ""
        Write-Output "FALLOS: $($script:fallos.Count) desfase(s) entre el manual y la configuración viva:"
        foreach ($f in $script:fallos) { Write-Output "   - $f" }
        Write-Output ""
        Write-Output "   ($($script:ok) comprobaciones correctas)"
    } elseif ($SinEspejo) {
        Write-Output "SIN DESFASES ($($script:ok) comprobaciones): manual, inventario, copias y sistema coherentes (espejo omitido: -SinEspejo)"
    } else {
        Write-Output "SIN DESFASES ($($script:ok) comprobaciones): manual, inventario, copias, espejo y sistema coherentes"
    }
}
exit $(if ($script:fallos.Count -gt 0) { 1 } else { 0 })
