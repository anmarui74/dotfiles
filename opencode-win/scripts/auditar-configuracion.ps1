# auditar-configuracion.ps1 - Auditoria PROFUNDA de los manuales contra la configuracion real.
# ---------------------------------------------------------------------------------------------
# Complementa a check-documentacion.ps1 (que solo comprueba un conjunto fijo de cadenas).
# Aqui se contrastan los datos que de verdad cambian con el tiempo:
#   - versiones de OpenCode (CLI y app de escritorio) y de las herramientas (node, python, go...)
#   - TODOS los modelos NVIDIA declarados (no solo el tamano del whitelist)
#   - MCPs, agentes, limites del modelo local, compactacion y tool_output
#   - estado real de las tareas programadas (backup y verificacion NVIDIA)
# Opcionalmente (-Nvidia) verifica en vivo el whitelist contra la API de NVIDIA (HTTP + tok/s
# + tool calling). Sin -Nvidia no toca la red.
#
# Uso:
#   powershell -ExecutionPolicy Bypass -File auditar-configuracion.ps1
#   powershell -ExecutionPolicy Bypass -File auditar-configuracion.ps1 -Nvidia
#   powershell -ExecutionPolicy Bypass -File auditar-configuracion.ps1 -Quiet
#
# Codigos de salida: 0 = sin desfases · 1 = desfases · 2 = solo avisos
# ---------------------------------------------------------------------------------------------
[CmdletBinding()]
param(
  [string]$BackupRoot = "D:\Linux\Config\opencode-win",
  [string]$ConfigRoot = (Join-Path $env:USERPROFILE ".config\opencode"),
  [switch]$Nvidia,
  [switch]$Quiet
)

$ErrorActionPreference = "Continue"
$DocDir = Join-Path $BackupRoot "documentacion"
$AgentsCfg = Join-Path $ConfigRoot "AGENTS.md"

$script:Oks = 0
$script:Desfases = @()
$script:Avisos = @()
$script:cache = @{}

function Ok($m)     { $script:Oks++; if (-not $Quiet) { Write-Host "  [OK]   $m" -ForegroundColor Green } }
function Drift($m)  { Write-Host "  [DRIFT] $m" -ForegroundColor Red; $script:Desfases += $m }
function Aviso($m)  { Write-Host "  [AVISO] $m" -ForegroundColor Yellow; $script:Avisos += $m }

function Get-Texto([string]$p) {
  if (-not $script:cache.ContainsKey($p)) {
    $script:cache[$p] = if (Test-Path -LiteralPath $p) { Get-Content -LiteralPath $p -Raw -Encoding UTF8 } else { $null }
  }
  return $script:cache[$p]
}

# Busca el literal en el documento; si falta -> desfase
function Debe([string]$ruta, [string]$texto, [string]$desc) {
  $t = Get-Texto $ruta
  $fich = Split-Path $ruta -Leaf
  if ($null -eq $t) { Drift ("falta el documento " + $ruta); return }
  if ($t.IndexOf($texto, [System.StringComparison]::Ordinal) -ge 0) { Ok ($fich + " : " + $desc) }
  else { Drift ($fich + " : no contiene '" + $texto + "' (" + $desc + ")") }
}

# Busca una expresion regular en el documento; si no aparece -> desfase
function DebeRegex([string]$ruta, [string]$patron, [string]$desc) {
  $t = Get-Texto $ruta
  $fich = Split-Path $ruta -Leaf
  if ($null -eq $t) { Drift ("falta el documento " + $ruta); return }
  if ([regex]::IsMatch($t, $patron)) { Ok ($fich + " : " + $desc) }
  else { Drift ($fich + " : no coincide /" + $patron + "/ (" + $desc + ")") }
}

function Leer-JsonC([string]$p) {
  if (-not (Test-Path -LiteralPath $p)) { return $null }
  try {
    $texto = [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8)
    $texto = [regex]::Replace($texto, '/\*.*?\*/', '', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    $sb = New-Object System.Text.StringBuilder
    $inStr = $false
    for ($i = 0; $i -lt $texto.Length; $i++) {
      $ch = $texto[$i]
      if ($inStr) {
        [void]$sb.Append($ch)
        if ($ch -eq '"' -and $i -gt 0 -and $texto[$i-1] -ne '\') { $inStr = $false }
        continue
      }
      if ($ch -eq '"') { $inStr = $true; [void]$sb.Append($ch); continue }
      if ($ch -eq '/' -and $i + 1 -lt $texto.Length -and $texto[$i+1] -eq '/') {
        while ($i -lt $texto.Length -and $texto[$i] -ne "`n") { $i++ }
        [void]$sb.Append("`n"); continue
      }
      [void]$sb.Append($ch)
    }
    return ($sb.ToString() | ConvertFrom-Json)
  } catch {
    Drift ("JSONC invalido: " + $p + " -> " + $_.Exception.Message)
    return $null
  }
}

# Version real de una herramienta: ejecuta el comando y extrae el primer \d+.\d+... de la salida
function Get-VersionHerramienta {
  param([string]$Comando, [string]$Arg, [string]$Patron = '\d+\.\d+(\.\d+)?([.-]\d+)?')
  try {
    $salida = if ($Arg) { & $Comando $Arg 2>&1 } else { & $Comando 2>&1 }
    $texto = ($salida | Out-String)
    $m = [regex]::Match($texto, $Patron)
    if ($m.Success) { return $m.Value }
    return $null
  } catch { return $null }
}

Write-Host "== Auditoria profunda: manuales vs configuracion real ==" -ForegroundColor Cyan

# ---------------------------------------------------------------------------------------------
# 0) Configuracion real
# ---------------------------------------------------------------------------------------------
$cfg  = Leer-JsonC (Join-Path $ConfigRoot "opencode.jsonc")
$cliCfg = Leer-JsonC (Join-Path $ConfigRoot "cli.json")
$pkg  = Leer-JsonC (Join-Path $ConfigRoot "package.json")
if ($null -eq $cfg) {
  Write-Host "RESULTADO: no se puede leer opencode.jsonc -> auditoria imposible" -ForegroundColor Red
  exit 1
}

$doc04 = Join-Path $DocDir "04-perfiles-opencode-json.md"
$doc02 = Join-Path $DocDir "02-configuracion-lmstudio.md"
$doc05 = Join-Path $DocDir "05-configuracion-adicional.md"
$docVer = Join-Path $DocDir "verificacion-configuracion.md"
$readmeCfg = Join-Path $ConfigRoot "README.md"

# ---------------------------------------------------------------------------------------------
# 1) Versiones de OpenCode
# ---------------------------------------------------------------------------------------------
Write-Host ""
Write-Host "-- Versiones de OpenCode --" -ForegroundColor DarkGray
$vCli = Get-VersionHerramienta -Comando "opencode" -Arg "--version"
if ($vCli) {
  Debe $readmeCfg $vCli "version del CLI (@opencode/cli) en el README activo"
  Debe $doc04 $vCli "version del CLI en el manual de perfiles"
  Debe $doc02 $vCli "version del CLI en el manual de LM Studio"
} else { Aviso "no se pudo obtener 'opencode --version'" }

$exeDesktop = Join-Path $env:LOCALAPPDATA "Programs\ai.opencode.desktop\OpenCode.exe"
if (Test-Path -LiteralPath $exeDesktop) {
  $vDesk = (Get-Item -LiteralPath $exeDesktop).VersionInfo.ProductVersion
  $vDeskCorto = ($vDesk -split '\.')[0..2] -join '.'
  if ($vDeskCorto) { Debe $readmeCfg $vDeskCorto "version de la app de escritorio" }
} else { Aviso ("no se encontro la app de escritorio en " + $exeDesktop) }

# ---------------------------------------------------------------------------------------------
# 2) Versiones de herramientas (LSP y utilidades)
# ---------------------------------------------------------------------------------------------
Write-Host ""
Write-Host "-- Versiones de herramientas --" -ForegroundColor DarkGray
$herramientas = [ordered]@{
  'node'    = @{ Cmd = 'node';    Arg = '-v';        Patron = '\d+\.\d+\.\d+' }
  'npm'     = @{ Cmd = 'npm';     Arg = '-v';        Patron = '\d+\.\d+\.\d+' }
  'python'  = @{ Cmd = 'C:\Python314\python.exe'; Arg = '--version'; Patron = '\d+\.\d+\.\d+' }
  'go'      = @{ Cmd = 'go';      Arg = 'version';   Patron = 'go\d+\.\d+(\.\d+)?' }
  'gopls'   = @{ Cmd = 'gopls';   Arg = 'version';   Patron = 'v\d+\.\d+\.\d+' }
  'clangd'  = @{ Cmd = 'clangd';  Arg = '--version'; Patron = 'version \d+\.\d+\.\d+' }
  'rust'    = @{ Cmd = 'rustc';   Arg = '--version'; Patron = '\d+\.\d+\.\d+' }
  'marksman'= @{ Cmd = 'marksman';Arg = '--version'; Patron = '\d{4}-\d{2}-\d{2}' }
  'git'     = @{ Cmd = 'git';     Arg = '--version'; Patron = '\d+\.\d+\.\d+' }
}
$vers = @{}
foreach ($k in $herramientas.Keys) {
  $h = $herramientas[$k]
  if (-not (Get-Command $h.Cmd -ErrorAction SilentlyContinue) -and -not (Test-Path -LiteralPath $h.Cmd)) {
    Aviso ("herramienta no encontrada: " + $k); continue
  }
  $raw = Get-VersionHerramienta -Comando $h.Cmd -Arg $h.Arg -Patron $h.Patron
  if (-not $raw) { Aviso ("no se pudo obtener la version de " + $k); continue }
  $vers[$k] = ($raw -replace '^[a-zA-Z ]+', '').Trim()
}

# Tabla del manual 04 (LSP) y fila "Herramientas" del informe de verificacion
$pares04 = @{
  'go' = '| Go | '; 'gopls' = '| gopls | '; 'clangd' = '| LLVM / clangd | '
  'marksman' = '| marksman | '
}
foreach ($k in $pares04.Keys) {
  if ($vers.ContainsKey($k)) {
    Debe $doc04 ($pares04[$k] + $vers[$k]) ("version real de " + $k + " en el manual 04")
  }
}
if ($vers.ContainsKey('rust')) {
  DebeRegex $doc04 ('rustup / Rust\s*\|\s*[\d.]+\s*/\s*' + [regex]::Escape($vers['rust']) + '\s*\|') "version real de Rust en el manual 04"
}
$tVer = Get-Texto $docVer
if ($null -eq $tVer) { Drift "falta el informe de verificacion (verificacion-configuracion.md)" }
else {
  $lineaHerr = (($tVer -split "`n") | Where-Object { $_ -match 'Herramientas' -and $_ -match 'Node' } | Select-Object -First 1)
  if (-not $lineaHerr) { Drift "verificacion-configuracion.md : falta la fila 'Herramientas' con las versiones" }
  else {
    $mapa = @{ 'node' = 'Node'; 'npm' = 'npm'; 'python' = 'Python'; 'go' = 'Go'; 'gopls' = 'gopls'
               'clangd' = 'clangd'; 'rust' = 'Rust'; 'marksman' = 'marksman'; 'git' = 'git' }
    foreach ($k in $mapa.Keys) {
      if (-not $vers.ContainsKey($k)) { continue }
      $etiqueta = [regex]::Escape($mapa[$k])
      $m = [regex]::Match($lineaHerr, $etiqueta + '\s+v?([0-9][0-9A-Za-z.\-]*)')
      if (-not $m.Success) { Drift ("verificacion-configuracion.md : no se encontro la version de " + $k + " en la fila Herramientas") }
      elseif ($m.Groups[1].Value -ne $vers[$k]) {
        Drift ("verificacion-configuracion.md : " + $k + " documentado " + $m.Groups[1].Value + " pero real " + $vers[$k])
      } else { Ok ("verificacion-configuracion.md : " + $k + " " + $vers[$k]) }
    }
  }
}

# ---------------------------------------------------------------------------------------------
# 3) NVIDIA: TODOS los modelos declarados deben estar documentados
# ---------------------------------------------------------------------------------------------
Write-Host ""
Write-Host "-- Whitelist NVIDIA (modelos declarados) --" -ForegroundColor DarkGray
$modelosNv = @()
try {
  if ($null -ne $cfg.providers.PSObject.Properties['nvidia'] -and $null -ne $cfg.providers.nvidia.PSObject.Properties['models']) {
    $modelosNv = @($cfg.providers.nvidia.models.PSObject.Properties | ForEach-Object { $_.Name })
  }
} catch { }
if ($modelosNv.Count -eq 0) { Aviso "el perfil no declara providers.nvidia.models" }
else {
  foreach ($m in $modelosNv) {
    Debe $doc04 $m ("modelo NVIDIA declarado en el perfil")
    Debe $AgentsCfg $m ("modelo NVIDIA en AGENTS.md")
  }
  $t4 = Get-Texto $doc04
  if ($t4) {
    $mm = [regex]::Match($t4, 'Whitelist actual \((\d+)')
    if (-not $mm.Success) { Drift "04 : falta el recuento 'Whitelist actual (N'" }
    elseif ([int]$mm.Groups[1].Value -ne $modelosNv.Count) {
      Drift ("04 : dice " + $mm.Groups[1].Value + " modelos y el perfil declara " + $modelosNv.Count)
    } else { Ok ("04 : recuento del whitelist = " + $modelosNv.Count) }
  }
  $t5 = Get-Texto $doc05
  if ($t5) {
    $m5 = [regex]::Match($t5, '(\d+) modelos declarados')
    if (-not $m5.Success) { Drift "05 : falta el recuento 'N modelos declarados'" }
    elseif ([int]$m5.Groups[1].Value -ne $modelosNv.Count) {
      Drift ("05 : dice " + $m5.Groups[1].Value + " modelos declarados y el perfil tiene " + $modelosNv.Count)
    } else { Ok ("05 : modelos declarados = " + $modelosNv.Count) }
  }
  $tr = Get-Texto $readmeCfg
  if ($tr) {
    $mr = [regex]::Match($tr, 'whitelist de (\d+)')
    if (-not $mr.Success) { Drift "README activo : falta 'whitelist de N'" }
    elseif ([int]$mr.Groups[1].Value -ne $modelosNv.Count) {
      Drift ("README activo : dice whitelist de " + $mr.Groups[1].Value + " y el perfil tiene " + $modelosNv.Count)
    } else { Ok ("README activo : whitelist de " + $modelosNv.Count) }
  }
  # El bloque JSON de ejemplo del manual 04 debe listar EXACTAMENTE los mismos modelos
  # que el perfil (se parsea el bloque para admitir entradas con metadata, no solo `{}`).
  if ($t4) {
    $mBloque = [regex]::Match($t4, '(?s)```jsonc\s*(\{.*?\})\s*```')
    if ($mBloque.Success) {
      try {
        $cfgBloque = ($mBloque.Groups[1].Value | ConvertFrom-Json)
        $enBloque = @($cfgBloque.providers.nvidia.models.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object -Unique)
        if ($enBloque.Count -gt 0) {
          $faltan = @($modelosNv | Where-Object { $enBloque -notcontains $_ })
          $sobran = @($enBloque | Where-Object { $modelosNv -notcontains $_ })
          if ($faltan.Count -eq 0 -and $sobran.Count -eq 0) {
            Ok ("04 : el bloque JSON de models coincide (" + $enBloque.Count + " modelos)")
          } else {
            if ($faltan.Count -gt 0) { Drift ("04 : el bloque JSON de models no lista: " + ($faltan -join ', ')) }
            if ($sobran.Count -gt 0) { Drift ("04 : el bloque JSON de models lista modelos que el perfil no tiene: " + ($sobran -join ', ')) }
          }
        }
      } catch {
        Drift ("04 : el bloque JSON del perfil global no se puede parsear -> " + $_.Exception.Message)
      }
    }
  }
}

# ---------------------------------------------------------------------------------------------
# 4) Perfil: modelo, agentes, MCPs, limites y compactacion
# ---------------------------------------------------------------------------------------------
Write-Host ""
Write-Host "-- Perfil, agentes y contexto --" -ForegroundColor DarkGray
$modeloRaiz = [string]$cfg.model
if ($modeloRaiz) {
  Debe $doc04 $modeloRaiz "modelo raiz"
  Debe $readmeCfg $modeloRaiz "modelo raiz en el README activo"
}
foreach ($a in $cfg.agents.PSObject.Properties) {
  if ($a.Value.model) { Debe $doc04 ([string]$a.Value.model) ("modelo del agente " + $a.Name) }
}
$mcpNombres = @($cfg.mcp.servers.PSObject.Properties | ForEach-Object { $_.Name })
foreach ($n in $mcpNombres) { Debe $doc04 $n ("MCP declarado: " + $n) }
$lspN = @($cfg.lsp.PSObject.Properties).Count
Debe $doc04 ([string]$lspN + " servidores LSP") "numero de servidores LSP"
Debe $doc04 ([string]$mcpNombres.Count + " MCPs") "numero de MCPs"

try {
  $lm = @($cfg.providers.local.models.PSObject.Properties)[0]
  $ctx = [string]$lm.Value.limit.context
  $out = [string]$lm.Value.limit.output
  if ($ctx -and $out) { Debe $doc02 ('"limit": { "context": ' + $ctx + ', "output": ' + $out + ' }') "limites del modelo local" }
} catch { Aviso "no se pudo leer providers.local.models" }

try {
  $buf = [string]$cfg.compaction.buffer
  $keep = [string]$cfg.compaction.keep.tokens
  $ml = [string]$cfg.tool_output.max_lines
  $mb = [string]$cfg.tool_output.max_bytes
  if ($buf) { DebeRegex $doc04 ('"buffer"\s*:\s*"' + [regex]::Escape($buf) + '"') "buffer de compactacion" }
  if ($keep) { DebeRegex $doc04 ('"tokens"\s*:\s*' + [regex]::Escape($keep) + '\b') "tokens que se conservan al compactar" }
  if ($ml) { DebeRegex $doc04 ('"max_lines"\s*:\s*' + [regex]::Escape($ml) + '\s*,\s*"max_bytes"\s*:\s*' + [regex]::Escape($mb)) "limites de tool_output" }
} catch { Aviso "no se pudo leer compaction/tool_output" }

if ($pkg -and $pkg.dependencies) {
  foreach ($d in $pkg.dependencies.PSObject.Properties) { Debe $doc04 $d.Name ("dependencia npm " + $d.Name) }
}

# ---------------------------------------------------------------------------------------------
# 5) Tareas programadas
# ---------------------------------------------------------------------------------------------
Write-Host ""
Write-Host "-- Tareas programadas --" -ForegroundColor DarkGray
try {
  $tBackup = Get-ScheduledTask -TaskName "OpenCode-Backup" -ErrorAction Stop
  $act = ($tBackup.Actions | ForEach-Object { [string]$_.Arguments }) -join ' '
  if ($act -match 'backup-completo\.ps1') { Ok "tarea OpenCode-Backup -> backup-completo.ps1" }
  else { Drift "la tarea OpenCode-Backup no apunta a backup-completo.ps1" }
  $infoB = Get-ScheduledTaskInfo -TaskName "OpenCode-Backup" -ErrorAction SilentlyContinue
  # 0 = correcto · 2 = terminado con avisos (no es un fallo) · 267009 = 0x41301 (en ejecucion:
  # es lo que devuelve cuando el auditor corre DENTRO de la propia tarea) · otro = abortado/error
  if ($infoB -and $infoB.LastTaskResult -ne 0 -and $infoB.LastTaskResult -ne 2 -and $infoB.LastTaskResult -ne 267009) {
    Aviso ("ultima ejecucion de OpenCode-Backup con codigo " + $infoB.LastTaskResult + " (" + $infoB.LastRunTime + ")")
  }
} catch { Aviso "no existe la tarea OpenCode-Backup" }

try {
  $tNv = Get-ScheduledTask -TaskName "OpenCode-Nvidia-Whitelist" -ErrorAction Stop
  Ok "tarea OpenCode-Nvidia-Whitelist registrada"
  if ($tNv.Settings.DisallowStartIfOnBatteries -or $tNv.Settings.StopIfGoingOnBatteries) {
    Aviso "la tarea NVIDIA se rechaza con 0x800710E0 con el portatil a bateria (condiciones de energia activas)"
  }
  $logNv = Join-Path $ConfigRoot "data\nvidia-whitelist.log"
  if (Test-Path -LiteralPath $logNv) {
    $fecha = (Get-Item -LiteralPath $logNv).LastWriteTime
    $dias = [int]((Get-Date) - $fecha).TotalDays
    if ($dias -gt 45) { Aviso ("el log del whitelist NVIDIA no se escribe desde hace " + $dias + " dias") }
    else { Ok ("log del whitelist NVIDIA actualizado hace " + $dias + " dias") }
  } else { Aviso "no existe data\nvidia-whitelist.log" }
} catch { Aviso "no existe la tarea OpenCode-Nvidia-Whitelist" }

# ---------------------------------------------------------------------------------------------
# 6) Opcional: verificacion en vivo del whitelist NVIDIA
# ---------------------------------------------------------------------------------------------
if ($Nvidia) {
  Write-Host ""
  Write-Host "-- NVIDIA en vivo (HTTP 200 + tok/s + tool calling) --" -ForegroundColor DarkGray
  $auth = Join-Path $env:USERPROFILE ".local\share\opencode\auth.json"
  $key = $null
  try { $key = (Get-Content -LiteralPath $auth -Raw -Encoding UTF8 | ConvertFrom-Json).nvidia.key } catch { }
  if ([string]::IsNullOrWhiteSpace($key)) { Aviso "sin API key de NVIDIA en auth.json: se omite la verificacion en vivo" }
  else {
    $hdr = @{ Authorization = "Bearer $key"; "Content-Type" = "application/json" }
    foreach ($m in $modelosNv) {
      $body = @{ model = $m; messages = @(@{ role = 'user'; content = 'hola' }); max_tokens = 5 } | ConvertTo-Json -Depth 6
      $code = 0
      try {
        $r = Invoke-RestMethod -Uri "https://integrate.api.nvidia.com/v1/chat/completions" -Method Post -Headers $hdr -Body $body -TimeoutSec 60
        $code = 200
      } catch {
        try { if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode } } catch { }
      }
      if ($code -eq 200) { Ok ("NVIDIA " + $m + " HTTP 200") }
      elseif ($code -eq 410) { Drift ("NVIDIA " + $m + " HTTP 410 Gone: retirado, hay que quitarlo del perfil") }
      elseif ($code -eq 404 -or $code -eq 400) { Drift ("NVIDIA " + $m + " HTTP " + $code + ": sin endpoint de chat, hay que quitarlo del perfil") }
      else { Aviso ("NVIDIA " + $m + " HTTP " + $code + " (posible fallo transitorio)") }
    }
  }
}

# ---------------------------------------------------------------------------------------------
# 7) Resultado
# ---------------------------------------------------------------------------------------------
Write-Host ""
Write-Host ("Comprobaciones OK: " + $script:Oks + " · desfases: " + $script:Desfases.Count + " · avisos: " + $script:Avisos.Count) -ForegroundColor Cyan
if ($script:Desfases.Count -gt 0) {
  Write-Host ""
  Write-Host "DESFASES:" -ForegroundColor Red
  foreach ($d in $script:Desfases) { Write-Host ("  - " + $d) -ForegroundColor Red }
  Write-Host "RESULTADO: auditoria con desfases -> ACTUALIZAR LOS MANUALES" -ForegroundColor Red
  exit 1
}
if ($script:Avisos.Count -gt 0) {
  Write-Host ""
  Write-Host "AVISOS:" -ForegroundColor Yellow
  foreach ($a in $script:Avisos) { Write-Host ("  - " + $a) -ForegroundColor Yellow }
  Write-Host "RESULTADO: sin desfases, con avisos" -ForegroundColor Yellow
  exit 2
}
Write-Host "RESULTADO: OK (manuales y configuracion coherentes al detalle)" -ForegroundColor Green
exit 0
