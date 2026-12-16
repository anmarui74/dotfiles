<#
  backup-completo-win.ps1 — «Haz un backup» de Hermes en Windows, de principio a fin.

  Encadena los pasos del esquema (AGENTS-WIN.md §Procedimientos) en una sola pasada:
    1. Backup          backup-hermes.ps1  (puerta check-setup-win → sesion-hermes\ → documentos\ →
                                          ZIP → retención → dotfiles sano → réplica F:\ → copia publicada)
    2. Verificación    del paquete recién creado: ZIP de hoy y su tamaño, hash de config.yaml igual al
                       activo, sin state.db/sessions/executions.db, credenciales dentro, dotfiles sin
                       claves, réplica en la home de Linux y tarea programada registrada.
    3. Auditoría previa  hermes-auditoria-manual.ps1 -SinEspejo: contrasta el manual y el inventario con
                       el sistema vivo ANTES de tocar el vault. Si sale en rojo, el paso 4 no se
                       ejecuta: un manual sin validar no llega al espejo, y un manual corregido no
                       muere en el deadlock de «nota del vault desfasada» (auditar -> espejar -> auditar).
    4. Espejo Obsidian notas de la carpeta Hermes-win del vault, al día y en LF (y aviso si el SOUL
                       de este equipo no coincide con su nota 💻 Identidad de Hermes — SOUL.md).
    5. Auditoría final hermes-auditoria-manual.ps1 ya con el espejo refrescado: manual, inventario y
                       notas del vault contra la configuración viva (con -SinEspejo se omite el vault
                       en las dos pasadas).
    6. Lado Linux      verifica el completo de Linux (lo lanza su timer cada 30 min: sync-hermes.sh):
                       tarball fresco en Config/hermes/backups/hermes, sync.log cerrado con «espejo al
                       día · auditoría sin desfases», dotfiles saneados sin credenciales y notas del
                       vault de Linux en LF. Solo lectura: no ejecuta nada del lado Linux.

  Uso:
    powershell -NoProfile -ExecutionPolicy Bypass -File D:\Linux\Config\Hermes-Win\backup-completo-win.ps1
    ... -Disco D          fuerza la letra del disco compartido (por defecto se busca por la marca)
    ... -SinEspejo        no toca el vault de Obsidian
    ... -SinAuditoria     no ejecuta la auditoría del manual
    ... -Json             resumen final en JSON (para consumo por máquina)

  Salida: 0 = todo correcto · 1 = algún fallo (se detalla) · 2 = error de entorno (no hay esquema)

  IMPORTANTE: guardar este fichero en UTF-8 **con BOM** (los emojis de las rutas del vault se
  corrompen si PowerShell 5.1 lo lee en ANSI). Es el mismo requisito que hermes-auditoria-manual.ps1.
#>
[CmdletBinding()]
param(
    [string]$Disco = '',
    [switch]$SinEspejo,
    [switch]$SinAuditoria,
    [switch]$Json
)

$ErrorActionPreference = 'Continue'

$script:ok = 0
$script:fallos = New-Object System.Collections.ArrayList
$script:avisos = New-Object System.Collections.ArrayList

function Titulo([string]$t) { Write-Host ''; Write-Host "── $t ──" }
function Bien([string]$m)   { Write-Host "   [ok] $m"; $script:ok++ }
function Avisa([string]$m)  { Write-Host "   [aviso] $m"; [void]$script:avisos.Add($m) }
function Falla([string]$m)  { Write-Host "   [FALLO] $m"; [void]$script:fallos.Add($m) }

function Find-Raiz {
    param([string]$Letra = '')
    if ($Letra -ne '') {
        $r = "${Letra}:\Linux"
        if (Test-Path -LiteralPath $r) { return $r }
        return $null
    }
    foreach ($l in ([char[]](68..90))) {
        $marca = "${l}:\HermesSync\.hermes-sync"
        try { if (Test-Path -LiteralPath $marca) { return "${l}:\Linux" } } catch { }
    }
    return $null
}

function Find-HomeLinux {
    # La partición btrfs de CachyOS cambia de letra entre arranques: se identifica por su marca.
    foreach ($l in ([char[]](68..90))) {
        $marca = "${l}:\@home\antonio\.hermes"
        try { if (Test-Path -LiteralPath $marca) { return "${l}:\@home\antonio" } } catch { }
    }
    return $null
}

function Sha256-DeTexto {
    param([byte[]]$Bytes)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return (-join ($sha.ComputeHash($Bytes) | ForEach-Object { $_.ToString('x2') })) }
    finally { $sha.Dispose() }
}

function Normalizar-Md {
    # Texto tal como debe quedar en el vault: LF, sin BOM y sin la línea en blanco inicial.
    param([string]$Texto)
    $t = $Texto -replace "`r`n", "`n"
    $t = $t.TrimStart([char]0xFEFF)
    while ($t.StartsWith("`n")) { $t = $t.Substring(1) }
    return $t.TrimEnd("`n")
}

# ── 0. Entorno ─────────────────────────────────────────────────────────────────────────
$RaizLinux = Find-Raiz -Letra $Disco
if (-not $RaizLinux) {
    Write-Host 'ERROR: no encuentro el disco compartido (busco <letra>:\HermesSync\.hermes-sync).'
    Write-Host '       Indica la letra con -Disco D si el disco está montado en otra.'
    exit 2
}
$Base = Join-Path $RaizLinux 'Config\Hermes-Win'
$BackupDir = Join-Path $Base 'backups'
$Dotfiles = Join-Path $RaizLinux 'Documentos\dotfiles\hermes-win'
$HermesHome = if ($env:HERMES_HOME) { $env:HERMES_HOME }
              elseif ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'hermes' }
              else { '' }
if (-not (Test-Path -LiteralPath (Join-Path $Base 'backup-hermes.ps1'))) {
    Write-Host "ERROR: no encuentro el esquema en $Base"
    exit 2
}

Write-Host "== backup-completo-win.ps1 — $(Get-Date -Format 'dd/MM/yyyy HH:mm') =="
Write-Host "   Esquema:  $Base"
Write-Host "   Hermes:   $HermesHome"

$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

# ── 1. Backup ──────────────────────────────────────────────────────────────────────────
Titulo '1. Backup (backup-hermes.ps1)'
$par = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $Base 'backup-hermes.ps1'))
if ($Disco -ne '') { $par += @('-Disco', $Disco) }
$salidaBackup = & $psExe @par 2>&1
$rcBackup = $LASTEXITCODE
$salidaBackup | ForEach-Object { Write-Host "   $_" }
if ($rcBackup -ne 0) {
    Falla "el backup salió con código $rcBackup (revisar la salida de arriba; no se sigue)"
} else {
    Bien 'backup completado sin errores'
}

# ── 2. Verificación del paquete ────────────────────────────────────────────────────────
if ($rcBackup -eq 0) {
    Titulo '2. Verificación del paquete'
    Add-Type -AssemblyName System.IO.Compression.FileSystem

    $zip = Get-ChildItem -LiteralPath $BackupDir -Filter 'hermes-win-backup-*.zip' -ErrorAction SilentlyContinue |
           Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $zip) {
        Falla "no hay ningún ZIP en $BackupDir"
    } else {
        $hoy = (Get-Date).ToString('yyyyMMdd')
        if ($zip.Name -match "hermes-win-backup-$hoy-") { Bien "ZIP de hoy: $($zip.Name)" }
        else { Falla "el ZIP más reciente no es de hoy: $($zip.Name)" }
        $mb = [math]::Round($zip.Length / 1MB, 2)
        if ($zip.Length -gt 1MB) { Bien "tamaño $mb MB" } else { Avisa "el ZIP parece pequeño: $mb MB" }

        $z = [System.IO.Compression.ZipFile]::OpenRead($zip.FullName)
        try {
            $nombres = @($z.Entries | ForEach-Object { $_.FullName.Replace('\', '/') })
            Bien "$($nombres.Count) ficheros en el paquete"

            $prohibidos = @($nombres | Where-Object { $_ -match '(^|/)state\.db$' -or $_ -match '(^|/)sessions/' -or $_ -match '(^|/)executions\.db$' })
            if ($prohibidos.Count -eq 0) { Bien 'sin state.db, sessions/ ni executions.db (como debe ser)' }
            else { Falla ("el paquete lleva estado/histórico: " + (($prohibidos | Select-Object -First 3) -join ', ')) }

            foreach ($req in @('./credenciales/.env', './credenciales/auth.json', './INFO.txt', './restore-win.cmd')) {
                if ($nombres -contains $req) { Bien "incluye $req" } else { Falla "falta $req en el paquete" }
            }
            $mdEsquema = @(Get-ChildItem -LiteralPath (Join-Path $Base 'documentos') -Filter '*.md' -File -ErrorAction SilentlyContinue)
            if ($nombres -contains './SOUL.md' -and $nombres -contains './config.yaml') { Bien 'incluye config.yaml y SOUL.md' }
            else { Falla 'el paquete no lleva config.yaml y SOUL.md' }
            if ($mdEsquema.Count -ge 3) { Bien "$($mdEsquema.Count) markdown de configuración en documentos" }
            else { Falla "documentos/ debería tener los 3 markdown de configuración (hay $($mdEsquema.Count))" }
            $soulDoc = Join-Path $Base 'documentos\SOUL.md'
            $soulVivo = Join-Path $HermesHome 'SOUL.md'
            if ((Test-Path -LiteralPath $soulDoc) -and (Test-Path -LiteralPath $soulVivo)) {
                if ((Get-FileHash -LiteralPath $soulDoc -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $soulVivo -Algorithm SHA256).Hash) {
                    Bien 'documentos\SOUL.md es copia fiel del SOUL activo'
                } else {
                    Falla 'documentos\SOUL.md no coincide con el SOUL activo'
                }
            }

            # El hash del config.yaml del ZIP debe ser el del config.yaml activo: eso prueba que el
            # paquete no es de una configuración vieja.
            $entrada = $z.Entries | Where-Object { $_.FullName -eq './config.yaml' } | Select-Object -First 1
            $cfg = Join-Path $HermesHome 'config.yaml'
            if ($entrada -and (Test-Path -LiteralPath $cfg)) {
                $ms = New-Object System.IO.MemoryStream
                $st = $entrada.Open()
                try { $st.CopyTo($ms) } finally { $st.Close() }
                $hZip = Sha256-DeTexto -Bytes $ms.ToArray()
                $ms.Dispose()
                $hActivo = (Get-FileHash -LiteralPath $cfg -Algorithm SHA256).Hash.ToLower()
                if ($hZip -eq $hActivo) { Bien "config.yaml del ZIP idéntico al activo ($($hZip.Substring(0, 12))…)" }
                else { Falla "el config.yaml del ZIP NO coincide con el activo ($($hZip.Substring(0, 12))… vs $($hActivo.Substring(0, 12))…)" }
            } else {
                Falla 'no puedo comparar el config.yaml (falta en el ZIP o en el equipo)'
            }
        } finally { $z.Dispose() }
    }

    # Frontera de credenciales: la copia saneada nunca lleva claves.
    if (Test-Path -LiteralPath $Dotfiles) {
        $sucios = @(Get-ChildItem -LiteralPath $Dotfiles -Force | Where-Object {
            $_.Name -in @('.env', 'auth.json', 'credenciales', 'google_token.json', 'google_client_secret.json', 'gmail-app-password.txt')
        })
        if ($sucios.Count -eq 0) { Bien 'copia saneada (dotfiles\hermes-win) sin ficheros de credenciales' }
        else { Falla ('dotfiles\hermes-win tiene credenciales: ' + (($sucios | ForEach-Object { $_.Name }) -join ', ')) }

        $patrones = 'nvapi-[A-Za-z0-9]|oc_sk_[A-Za-z0-9]|sk-[A-Za-z0-9]{20}|AEMET_API_KEY\s*=\s*[A-Za-z0-9]|BEGIN [A-Z ]*PRIVATE KEY'
        $fugas = @(Get-ChildItem -LiteralPath $Dotfiles -Recurse -File -Force -ErrorAction SilentlyContinue |
                   Where-Object { $_.FullName -notmatch '\\\.git\\' -and $_.Length -lt 2MB } |
                   Select-String -Pattern $patrones -List -ErrorAction SilentlyContinue)
        if ($fugas.Count -eq 0) { Bien 'ni un patrón de clave en la copia saneada' }
        else { Falla ('posibles claves en dotfiles: ' + (($fugas | ForEach-Object { $_.Filename }) -join ', ')) }
    } else {
        Avisa "no existe la copia saneada $Dotfiles"
    }

    # Réplica en la home real de Linux (letra autodetectada).
    $homeLinux = Find-HomeLinux
    if ($homeLinux) {
        $rep = Join-Path $homeLinux 'Config\Hermes-Win\backups'
        if ($zip -and (Test-Path -LiteralPath (Join-Path $rep $zip.Name))) { Bien "réplica en la home de Linux ($($homeLinux.Substring(0,2))): $($zip.Name)" }
        else { Falla "la réplica de la home de Linux ($homeLinux) no tiene el ZIP de hoy" }
        $dotRep = Join-Path $homeLinux 'Documentos\dotfiles\hermes-win'
        if (Test-Path -LiteralPath (Join-Path $dotRep '.env')) { Falla 'la réplica de dotfiles lleva .env' }
        elseif (Test-Path -LiteralPath $dotRep) { Bien 'réplica de dotfiles sin credenciales' }
        else { Avisa "no existe la réplica de dotfiles en $dotRep" }
    } else {
        Avisa 'no encuentro la partición Linux de la home (@home\antonio): réplica no comprobada'
    }

    # Tarea programada del esquema.
    $tarea = Get-ScheduledTask -TaskName 'HermesBackup-Diario' -ErrorAction SilentlyContinue
    if ($tarea) {
        $info = $tarea | Get-ScheduledTaskInfo
        $prox = if ($info.NextRunTime) { ([datetime]$info.NextRunTime).ToString('dd/MM/yyyy HH:mm') } else { 'sin programar' }
        Bien "tarea HermesBackup-Diario registrada (próxima: $prox)"
        if ($info.LastTaskResult -notin @(0, 267009)) { Avisa "última pasada de la tarea con resultado $($info.LastTaskResult)" }
    } else {
        Falla 'la tarea HermesBackup-Diario no está registrada (registrar-tareas.ps1)'
    }

    # Dotfiles: si hay cambios sin commitear se dice y se para ahí. El commit lo hace Antonio.
    if (Test-Path -LiteralPath $Dotfiles) {
        $git = Get-Command git -ErrorAction SilentlyContinue
        if ($git) {
            $dotRepo = Split-Path -Parent $Dotfiles
            $porcelain = @(& git -C $dotRepo status --porcelain 2>$null)
            if ($LASTEXITCODE -eq 0) {
                $cambios = @($porcelain | Where-Object { $_ -match 'hermes-win' })
                if ($cambios.Count -gt 0) { Avisa "$($cambios.Count) fichero(s) de hermes-win en dotfiles con cambios sin commitear (commit/push los hace Antonio)" }
                else { Bien 'dotfiles\hermes-win sin cambios pendientes de commit' }
            } else {
                Avisa "no pude consultar git en $dotRepo"
            }
        }
    }
}

# ── 3. Auditoría previa, SIN espejo (un manual sin validar no llega al vault) ──────────
$preOk = $true
$auditor = Join-Path $Base 'hermes-auditoria-manual.ps1'
if ($SinAuditoria) {
    Titulo '3. Auditoría previa sin espejo (omitida: -SinAuditoria)'
} elseif (-not (Test-Path -LiteralPath $auditor)) {
    Titulo '3. Auditoría previa sin espejo'
    Falla "no existe $auditor"
    $preOk = $false
} else {
    Titulo '3. Auditoría previa sin espejo (valida antes de publicar en el vault)'
    $salidaPre = & $psExe @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $auditor, '-SinEspejo') 2>&1
    $rcPre = $LASTEXITCODE
    $salidaPre | ForEach-Object { Write-Host "   $_" }
    if ($rcPre -eq 0) { Bien 'auditoría previa en verde: manual e inventario coinciden con el sistema vivo' }
    elseif ($rcPre -eq 1) { Falla 'la auditoría previa ha encontrado desfases: NO se refresca el espejo (corregir el canónico y repetir)'; $preOk = $false }
    else { Falla "la auditoría previa no pudo ejecutarse (código $rcPre): NO se refresca el espejo"; $preOk = $false }
}

# ── 4. Espejo en Obsidian (carpeta Hermes-win del vault) ──────────────────────────────
if ($SinEspejo) {
    Titulo '4. Espejo Obsidian (omitido: -SinEspejo)'
} elseif (-not $preOk) {
    Titulo '4. Espejo en Obsidian (NO ejecutado: la auditoría previa está en rojo)'
} else {
    Titulo '4. Espejo en Obsidian (Hermes-win)'
    $vault = Join-Path $env:USERPROFILE 'MEGA\Obsidian\armarui74\Hermes-win'
    if (-not (Test-Path -LiteralPath $vault)) {
        Avisa "no existe el vault en $vault (MEGA sin sincronizar?): espejo no refrescado"
    } else {
        $pares = @(
            @{ Origen = (Join-Path $Base 'AGENTS-WIN.md');                                   Nota = '💻 Manual de Hermes en Windows — AGENTS-WIN.md' },
            @{ Origen = (Join-Path $Base 'SISTEMA-WINDOWS.md');                              Nota = '💻 Sistema — Inventario del equipo en Windows · SISTEMA-WINDOWS.md' },
            @{ Origen = (Join-Path $HermesHome 'backup\LEEME.md');                           Nota = '💻 Hermes en Windows — Copia de seguridad · LEEME.md' }
        )
        $escritas = 0
        foreach ($p in $pares) {
            $notaRuta = Join-Path $vault $p.Nota
            if (-not (Test-Path -LiteralPath $p.Origen)) { Avisa "sin origen para la nota «$($p.Nota)»: $($p.Origen)"; continue }
            if (-not (Test-Path -LiteralPath $notaRuta)) { Falla "nota ausente en el vault: $($p.Nota)"; continue }

            $origen = Normalizar-Md ([System.IO.File]::ReadAllText($p.Origen, [System.Text.Encoding]::UTF8))
            $actual = Normalizar-Md ([System.IO.File]::ReadAllText($notaRuta, [System.Text.Encoding]::UTF8))
            if ($origen -eq $actual) {
                Bien "al día: $($p.Nota)"
            } else {
                # Nota del vault = línea en blanco + origen verbatim, en LF y UTF-8 sin BOM.
                $texto = "`n" + $origen + "`n"
                [System.IO.File]::WriteAllText($notaRuta, $texto, (New-Object System.Text.UTF8Encoding($false)))
                Bien "refrescada: $($p.Nota)"
                $escritas++
            }
        }

        # Índice de la carpeta: que enlace todas las notas y que sus enlaces existan.
        $idx = Join-Path $vault '💻 README.md'
        if (-not (Test-Path -LiteralPath $idx)) {
            Falla 'falta el índice 💻 README.md en Hermes-win'
        } else {
            $textoIdx = Get-Content -LiteralPath $idx -Raw -Encoding UTF8
            $plano = $textoIdx.Replace('%20', ' ')
            $sinEnlace = @($pares | Where-Object { -not $plano.Contains([string]$_.Nota) } | ForEach-Object { $_.Nota })
            if ($sinEnlace.Count -eq 0) { Bien 'el índice enlaza las tres notas' }
            else { Falla ('notas sin enlazar en el índice: ' + ($sinEnlace -join ' | ')) }

            $rotos = @()
            foreach ($m in [regex]::Matches($textoIdx, '\]\(([^)]+)\)')) {
                $dest = [uri]::UnescapeDataString($m.Groups[1].Value)
                if ($dest -match '^(https?:|#|mailto:)') { continue }
                $dest = ($dest -split '#')[0]
                if ($dest -eq '') { continue }
                if (-not (Test-Path -LiteralPath (Join-Path $vault $dest)) -and
                    -not (Test-Path -LiteralPath (Join-Path $vault "$dest.md"))) { $rotos += $dest }
            }
            if ($rotos.Count -eq 0) { Bien 'sin enlaces rotos en el índice' }
            else { Falla ('enlaces rotos en el índice: ' + (($rotos | Select-Object -Unique) -join ', ')) }
        }

        # LF en todo el vault de la carpeta (bytes, no impresiones de grep).
        $conCrLf = @()
        foreach ($f in (Get-ChildItem -LiteralPath $vault -Filter '*.md' -File)) {
            $b = [System.IO.File]::ReadAllBytes($f.FullName)
            $n = 0; for ($i = 0; $i -lt $b.Length - 1; $i++) { if ($b[$i] -eq 13 -and $b[$i+1] -eq 10) { $n++ } }
            if ($n -gt 0) { $conCrLf += "$($f.Name) ($n)" }
        }
        if ($conCrLf.Count -eq 0) { Bien 'todas las notas en LF' }
        else { Falla ('notas con CRLF: ' + ($conCrLf -join ', ')) }

        # El SOUL es de los dos sistemas: aquí solo se comprueba que su nota diga lo mismo.
        $soul = Join-Path $HermesHome 'SOUL.md'
        $notaSoul = Join-Path (Join-Path $env:USERPROFILE 'MEGA\Obsidian\armarui74\Hermes') '💻 Identidad de Hermes — SOUL.md'
        if ((Test-Path -LiteralPath $soul) -and (Test-Path -LiteralPath $notaSoul)) {
            $a = (Normalizar-Md ([System.IO.File]::ReadAllText($soul, [System.Text.Encoding]::UTF8))) -replace '\s+', ' '
            $b = (Normalizar-Md ([System.IO.File]::ReadAllText($notaSoul, [System.Text.Encoding]::UTF8))) -replace '\s+', ' '
            if ($a.Trim() -eq $b.Trim()) { Bien 'SOUL.md coincide con su nota del vault' }
            else { Avisa 'SOUL.md y su nota del vault dicen cosas distintas: reconciliar (la nota la refresca Linux)' }
        }
    }
}

# ── 5. Auditoría final (ya con el espejo refrescado) ──────────────────────────────────
if ($SinAuditoria) {
    Titulo '5. Auditoría del manual (omitida: -SinAuditoria)'
} else {
    Titulo '5. Auditoría final de los markdown de configuración'
    if (-not (Test-Path -LiteralPath $auditor)) {
        Falla "no existe $auditor"
    } else {
        $parAud = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $auditor)
        if ($SinEspejo) { $parAud += '-SinEspejo' }
        $salidaAud = & $psExe @parAud 2>&1
        $rcAud = $LASTEXITCODE
        $salidaAud | ForEach-Object { Write-Host "   $_" }
        if ($rcAud -eq 0) { Bien 'manual e inventario coherentes con el sistema vivo' }
        elseif ($rcAud -eq 1) { Falla 'la auditoría ha encontrado desfases (ver la lista de arriba)' }
        else { Falla "la auditoría no pudo ejecutarse (código $rcAud)" }
    }
}

# ── 6. Lado Linux: su completo (backup + markdown + Obsidian) ─────────────────────────
Titulo '6. Lado Linux: backup, espejo y auditoría'
$homeLinux = Find-HomeLinux
if (-not $homeLinux) {
    Avisa 'no encuentro la partición de Linux (@home\antonio): no puedo comprobar su completo'
} else {
    $esquemaLinux = Join-Path $homeLinux 'Config\hermes'

    # 6.1 Tarball más reciente y su antigüedad (su timer pasa cada 30 min).
    $dirTar = Join-Path $esquemaLinux 'backups\hermes'
    $tars = @(Get-ChildItem -LiteralPath $dirTar -Filter 'hermes-backup-*.tar.gz' -File -ErrorAction SilentlyContinue |
              Sort-Object LastWriteTime -Descending)
    if ($tars.Count -eq 0) {
        Falla "Linux no tiene ningún tarball en $dirTar"
    } else {
        $edad = [math]::Round(((Get-Date) - $tars[0].LastWriteTime).TotalHours, 1)
        $tam = [math]::Round($tars[0].Length / 1MB, 2)
        if ($edad -le 26) { Bien "el completo de Linux está fresco: $($tars[0].Name) ($tam MB, hace $edad h)" }
        else { Avisa "el último completo de Linux es de hace $edad h ($($tars[0].Name)): Linux sin arrancar o su timer parado" }
    }

    # 6.2 sync.log: la última pasada tiene que cerrar con espejo al día y auditoría sin desfases.
    $logLinux = Join-Path $esquemaLinux 'sync.log'
    if (-not (Test-Path -LiteralPath $logLinux)) {
        Avisa "no existe $logLinux"
    } else {
        $lineasLog = @(Get-Content -LiteralPath $logLinux -Tail 90 -Encoding UTF8)
        $cierre = @($lineasLog | Where-Object { $_ -match 'Tarball verificado' } | Select-Object -Last 1)
        if ($cierre.Count -eq 0) {
            Avisa 'el sync.log de Linux no tiene ninguna pasada cerrada con verificación'
        } elseif ($cierre[0] -match 'espejo de Obsidian al d.a' -and $cierre[0] -match 'auditor.a sin desfases') {
            $fechaCierre = ''
            if ($cierre[0] -match '^\[([^\]]+)\]') { $fechaCierre = $Matches[1] }
            Bien "su completo cierra con espejo al día y auditoría sin desfases (última: $fechaCierre)"
        } else {
            Falla "el completo de Linux NO cierra limpio: $($cierre[0])"
        }
    }

    # 6.3 Copia saneada de dotfiles en Linux: sin ficheros de credenciales.
    $dotLinux = Join-Path $homeLinux 'Documentos\dotfiles\hermes'
    if (-not (Test-Path -LiteralPath $dotLinux)) {
        Avisa "no existe la copia saneada de Linux ($dotLinux)"
    } else {
        $sucios = @(Get-ChildItem -LiteralPath $dotLinux -Recurse -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -match '^\.env$|^auth\.json$|^google_|gmail-app-password' } |
                    ForEach-Object { $_.Name })
        if ($sucios.Count -eq 0) { Bien 'dotfiles de Linux sin ficheros de credenciales' }
        else { Falla ('dotfiles de Linux con credenciales: ' + (($sucios | Select-Object -Unique) -join ', ')) }
    }

    # 6.4 Espejo del vault en Linux (carpeta Hermes): notas presentes y en LF.
    $vaultLinux = Join-Path $homeLinux 'MEGA\Obsidian\armarui74\Hermes'
    if (-not (Test-Path -LiteralPath $vaultLinux)) {
        Avisa "no existe el espejo del vault de Linux ($vaultLinux)"
    } else {
        $notasLinux = @(Get-ChildItem -LiteralPath $vaultLinux -Filter '*.md' -File -ErrorAction SilentlyContinue)
        $crlfLinux = @()
        foreach ($f in $notasLinux) {
            $b = [System.IO.File]::ReadAllBytes($f.FullName)
            $n = 0; for ($i = 0; $i -lt $b.Length - 1; $i++) { if ($b[$i] -eq 13 -and $b[$i+1] -eq 10) { $n++ } }
            if ($n -gt 0) { $crlfLinux += $f.Name }
        }
        if ($notasLinux.Count -eq 0) {
            Falla "el espejo de Linux no tiene notas .md en $vaultLinux"
        } elseif ($crlfLinux.Count -gt 0) {
            Falla ('notas del espejo de Linux con CRLF: ' + ($crlfLinux -join ', '))
        } else {
            $ultimaNota = ($notasLinux | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
            Bien "espejo de Linux con $($notasLinux.Count) nota(s) en LF (última: $($ultimaNota.LastWriteTime.ToString('dd/MM HH:mm')))"
        }
    }
}

# ── 7. Resumen ────────────────────────────────────────────────────────────────────────
Write-Host ''
if ($script:fallos.Count -eq 0) {
    Write-Host "✅ BACKUP COMPLETO: $($script:ok) comprobaciones correctas, $($script:avisos.Count) aviso(s)."
    if ($zip) { Write-Host "   Paquete: $($zip.FullName)" }
    foreach ($a in $script:avisos) { Write-Host "   · $a" }
    if ($Json) {
        [pscustomobject]@{ resultado = 'ok'; comprobaciones = $script:ok; avisos = $script:avisos.Count; zip = if ($zip) { $zip.FullName } else { '' } } |
            ConvertTo-Json -Compress | Write-Output
    }
    exit 0
} else {
    Write-Host "❌ BACKUP CON FALLOS: $($script:fallos.Count) fallo(s), $($script:ok) comprobaciones correctas."
    foreach ($f in $script:fallos) { Write-Host "   ✗ $f" }
    foreach ($a in $script:avisos) { Write-Host "   · (aviso) $a" }
    if ($Json) {
        [pscustomobject]@{ resultado = 'fallos'; comprobaciones = $script:ok; fallos = @($script:fallos); avisos = @($script:avisos) } |
            ConvertTo-Json -Compress | Write-Output
    }
    exit 1
}
