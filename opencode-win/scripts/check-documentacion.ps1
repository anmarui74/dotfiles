# check-documentacion.ps1 - Verifica que los manuales Markdown reflejen la configuracion real.
# ---------------------------------------------------------------------------------------
# Compara los datos que aparecen en la documentacion con los ficheros de configuracion
# activos (opencode.jsonc, opencode-local.json, opencode-cloud.json, cli.json,
# package.json) y comprueba el formato obligatorio de los manuales (AGENTS.md).
#
# Uso:
#   powershell -ExecutionPolicy Bypass -File check-documentacion.ps1            (informa)
#   powershell -ExecutionPolicy Bypass -File check-documentacion.ps1 -Estricto  (exit 1 si hay desfases)
#   powershell -ExecutionPolicy Bypass -File check-documentacion.ps1 -Quiet
# ---------------------------------------------------------------------------------------
[CmdletBinding()]
param(
  [string]$BackupRoot = "D:\Linux\Config\opencode-win",
  [string]$ConfigRoot = (Join-Path $env:USERPROFILE ".config\opencode"),
  [switch]$Estricto,
  [switch]$Quiet
)

$ErrorActionPreference = "Continue"
$DocDir = Join-Path $BackupRoot "documentacion"
$script:warnings = @()
$script:errors = @()
$script:cache = @{}

function OK($m)    { if (-not $Quiet) { Write-Host "  [OK]   $m" -ForegroundColor Green } }
function WARN2($m) { Write-Host "  [WARN] $m" -ForegroundColor Yellow; $script:warnings += $m }
function ERR2($m)  { Write-Host "  [ERR]  $m" -ForegroundColor Red;    $script:errors   += $m }

Write-Host "== Verificando que la documentacion refleje la configuracion real ==" -ForegroundColor Cyan

function Read-Json($p) {
  if (-not (Test-Path -LiteralPath $p)) { ERR2 "No existe: $p"; return $null }
  try { return (Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json) }
  catch { ERR2 "JSON invalido: $p -> $($_.Exception.Message)"; return $null }
}

function Get-Texto([string]$p) {
  if (-not $script:cache.ContainsKey($p)) {
    $script:cache[$p] = if (Test-Path -LiteralPath $p) { Get-Content -LiteralPath $p -Raw -Encoding UTF8 } else { $null }
  }
  return $script:cache[$p]
}

function Check([string]$p, [string]$needle, [string]$desc, [switch]$Prohibido) {
  $t = Get-Texto $p
  if ($null -eq $t) { WARN2 ("Falta el documento: " + $p); return }
  $fich = Split-Path $p -Leaf
  $hay  = ($t.IndexOf($needle, [System.StringComparison]::Ordinal) -ge 0)
  if ($Prohibido) {
    if ($hay) { WARN2 ($fich + " : no deberia contener '" + $needle + "' (" + $desc + ")") }
    else      { OK   ($fich + " : " + $desc) }
  } else {
    if ($hay) { OK   ($fich + " : " + $desc) }
    else      { WARN2 ($fich + " : falta '" + $needle + "' (" + $desc + ")") }
  }
}

# --- 1) Datos reales de la configuracion -----------------------------------
$cfg    = Read-Json (Join-Path $ConfigRoot "opencode.jsonc")
$localP = Read-Json (Join-Path $ConfigRoot "opencode-local.json")
$cloudP = Read-Json (Join-Path $ConfigRoot "opencode-cloud.json")
$cli    = Read-Json (Join-Path $ConfigRoot "cli.json")
$pkgJ   = Read-Json (Join-Path $ConfigRoot "package.json")

if ($null -eq $cfg) {
  Write-Host ""
  Write-Host "RESULTADO: no se puede leer opencode.jsonc -> verificacion imposible" -ForegroundColor Red
  exit 1
}

$rootModel   = [string]$cfg.model
$defAgent    = [string]$cfg.default_agent
# OpenCode 2.4.x: los modelos NVIDIA se declaran en providers.nvidia.models
# (la clave providers.nvidia.whitelist ya no existe en el esquema). Se mantiene
# el fallback a whitelist para perfiles antiguos.
$nvidiaModels = @()
try {
  if ($null -ne $cfg.providers.PSObject.Properties['nvidia']) {
    $nv = $cfg.providers.nvidia
    if ($null -ne $nv.PSObject.Properties['models']) {
      $nvidiaModels = @($nv.models.PSObject.Properties | ForEach-Object { $_.Name })
    }
    if ($nvidiaModels.Count -eq 0 -and $null -ne $nv.PSObject.Properties['whitelist']) {
      $nvidiaModels = @($nv.whitelist)
    }
  }
} catch { }
$wlCount     = $nvidiaModels.Count
$nvidiaModel = [string]$cfg.agents.nvidia.model
$mmModel     = [string]$cfg.agents.multimodal.model
$mcpNames    = @($cfg.mcp.servers.PSObject.Properties | ForEach-Object { $_.Name })
$mcpCount    = $mcpNames.Count
$lspCount    = @($cfg.lsp.PSObject.Properties).Count
$localModel  = ''
$localCtx    = ''
$localOut    = ''
try {
  $lm = @($cfg.providers.local.models.PSObject.Properties)[0]
  $localModel = [string]$lm.Name
  $localCtx   = [string]$lm.Value.limit.context
  $localOut   = [string]$lm.Value.limit.output
} catch { }

$pluginPkg = ''
try { $pluginPkg = [string]$cli.plugins[0].package } catch { }

$deps = @()
if ($pkgJ -and $pkgJ.dependencies) {
  $deps = @($pkgJ.dependencies.PSObject.Properties | ForEach-Object { $_.Name })
}

$ver = $null
try {
  $out = & opencode --version 2>$null
  if ($out) {
    $raw = ([string]($out | Select-Object -First 1)).Trim()
    $mv  = [regex]::Match($raw, '\d+\.\d+\.\d+')
    if ($mv.Success) { $ver = $mv.Value }
  }
} catch { }

if (-not $Quiet) {
  Write-Host ("  Config: modelo=" + $rootModel + " | agente=" + $defAgent + " | nvidia=" + $wlCount + " | MCPs=" + $mcpCount + " | LSP=" + $lspCount + " | ver=" + $ver) -ForegroundColor DarkGray
}

# --- 2) README de la configuracion activa -----------------------------------
$readmeCfg = Join-Path $ConfigRoot "README.md"
if (Test-Path -LiteralPath $readmeCfg) {
  Check $readmeCfg $rootModel "modelo raiz"
  Check $readmeCfg $nvidiaModel "modelo del agente nvidia"
  Check $readmeCfg $mmModel "modelo del agente multimodal"
  Check $readmeCfg ("whitelist de " + $wlCount) "tamano del whitelist NVIDIA"
  Check $readmeCfg ("local/" + $localModel) "modelo local del provider"
  Check $readmeCfg ([string]$lspCount + " servidores") "numero de servidores LSP"
  foreach ($d in $deps) { Check $readmeCfg $d ("dependencia npm " + $d) }
  if ($ver) { Check $readmeCfg $ver "version de OpenCode" }
} else {
  WARN2 "Falta el README de la configuracion activa: $readmeCfg"
}

# --- 3) Manuales ------------------------------------------------------------
$docReadme = Join-Path $DocDir "README.md"
$doc02     = Join-Path $DocDir "02-configuracion-lmstudio.md"
$doc03     = Join-Path $DocDir "03-configuracion-voz.md"
$doc04     = Join-Path $DocDir "04-perfiles-opencode-json.md"
$doc05     = Join-Path $DocDir "05-configuracion-adicional.md"
$doc06     = Join-Path $DocDir "06-agents-md.md"

# 3.1) Indice de documentacion (usa los ids cortos, como los nombra el indice)
Check $docReadme ($rootModel.Split('/')[-1]) "modelo raiz"
Check $docReadme ($nvidiaModel.Split('/')[-1]) "modelo del agente nvidia"
Check $docReadme ($mmModel.Split('/')[-1]) "modelo del agente multimodal"
Check $docReadme ("Todos (" + $mcpCount + ")") "MCPs completos"
Check $docReadme ("whitelist de " + $wlCount + " modelos") "tamano del whitelist NVIDIA"
if ($ver) { Check $docReadme $ver "version de OpenCode" }

# 3.2) Perfiles y agentes
Check $doc04 $rootModel "modelo raiz"
foreach ($a in $cfg.agents.PSObject.Properties) {
  if ($a.Value.model) { Check $doc04 ([string]$a.Value.model) ("modelo del agente " + $a.Name) }
}
Check $doc04 ("Whitelist actual (" + $wlCount) "tamano del whitelist NVIDIA"
Check $doc04 ([string]$mcpCount + " MCPs") "numero de MCPs"
Check $doc04 ([string]$lspCount + " servidores LSP") "numero de servidores LSP"
Check $doc04 "compaction" "compactacion del contexto"
Check $doc04 "tool_output" "limite de salida de herramientas"
Check $doc04 "compaction.background" "compactacion en segundo plano"
if ($pluginPkg) { Check $doc04 "opencode-voice-modified" "plugin de voz registrado" }
if ($ver) { Check $doc04 $ver "version de OpenCode" }

# 3.3) LM Studio / provider local
Check $doc02 ("local/" + $localModel) "provider local"
if ($localCtx -and $localOut) {
  Check $doc02 ('"limit": { "context": ' + $localCtx + ', "output": ' + $localOut + ' }') "limites del modelo local"
}
Check $doc02 "@ai-sdk/openai-compatible" "SDK obsoleto (V1)" -Prohibido
Check $doc02 ("lmstudio/" + $localModel) "id de provider obsoleto (V1)" -Prohibido

# 3.4) Voz
if ($pluginPkg) { Check $doc03 $pluginPkg "plugin de voz en cli.json" }
Check $doc03 "4210" "puerto del servidor TTS"
Check $doc03 $localModel "modelo de normalizacion STT"

# 3.5) Configuracion adicional (debe reflejar AGENTS.md y los scripts actuales)
Check $doc05 "AEMET" "fuente del tiempo (AEMET)"
Check $doc05 "AEMET_API_KEY" "variable AEMET"
Check $doc05 "hardware-query.ps1" "consulta de hardware (CIM)"
Check $doc05 "check-documentacion.ps1" "verificador de documentacion"
Check $doc05 "backup-opencode.ps1" "orquestador del backup"
Check $doc05 "backup-completo.ps1" "orquestador del backup completo"

# 3.6) AGENTS.md al detalle
Check $doc06 "AEMET" "fuente del tiempo (AEMET)"
Check $doc06 "hardware-query.ps1" "consulta de hardware (CIM)"
Check $doc06 "timeline-completo.ps1" "script del timeline"
Check $doc06 "check-documentacion.ps1" "verificador de documentacion"

# --- 4) AGENTS.md activo documenta el flujo actual --------------------------
$agentsCfg = Join-Path $ConfigRoot "AGENTS.md"
if (Test-Path -LiteralPath $agentsCfg) {
  Check $agentsCfg "check-documentacion.ps1" "verificador de documentacion"
  Check $agentsCfg "backup-opencode.ps1" "orquestador del backup"
  Check $agentsCfg "backup-completo.ps1" "orquestador del backup completo"
} else {
  ERR2 "Falta AGENTS.md en la configuracion activa"
}

# --- 5) Formato obligatorio de los manuales --------------------------------
$patronTabla = '\|\s*[^|\r\n]*Estado[^|\r\n]*\|[^|\r\n]*Fecha[^|\r\n]*\|[^|\r\n]*Usuario[^|\r\n]*\|'
$patronIndice = '(?m)^##\s.*ndice'
if (Test-Path -LiteralPath $DocDir) {
  foreach ($f in Get-ChildItem -LiteralPath $DocDir -Filter "*.md" -File -ErrorAction SilentlyContinue) {
    if ($f.Name -like "_mojibake*") { continue }
    $t = Get-Texto $f.FullName
    if ($null -eq $t) { continue }
    if ($t -notmatch $patronTabla) { WARN2 ("Formato: " + $f.Name + " sin tabla de estado") }
    if (($f.Name -match '^\d{2}-') -or ($f.Name -eq 'README.md')) {
      if ($t -notmatch $patronIndice) { WARN2 ("Formato: " + $f.Name + " sin indice") }
    }
    if (-not ($t.TrimStart("`r", "`n") -match '^#\s')) { WARN2 ("Formato: " + $f.Name + " sin titulo H1") }
  }
} else {
  ERR2 "No existe la carpeta de documentacion: $DocDir"
}

# --- 6) Resultado y log -----------------------------------------------------
$log = Join-Path $ConfigRoot "data\documentacion-check.log"
try {
  New-Item -ItemType Directory -Path (Split-Path $log -Parent) -Force | Out-Null
  $ts   = (Get-Date).ToString('dd/MM/yyyy HH:mm:ss')
  Add-Content -LiteralPath $log -Value ("[" + $ts + "] check-documentacion: " + $script:warnings.Count + " desfase(s), " + $script:errors.Count + " error(es)") -Encoding UTF8
  foreach ($w in $script:warnings) { Add-Content -LiteralPath $log -Value ("    WARN: " + $w) -Encoding UTF8 }
  foreach ($e in $script:errors)   { Add-Content -LiteralPath $log -Value ("    ERR:  " + $e) -Encoding UTF8 }
} catch { }

Write-Host ""
if ($script:errors.Count -gt 0) {
  Write-Host "RESULTADO: $($script:errors.Count) error(es), $($script:warnings.Count) desfase(s) -> REVISAR LA DOCUMENTACION" -ForegroundColor Red
  exit 1
}
if ($script:warnings.Count -gt 0) {
  Write-Host "RESULTADO: $($script:warnings.Count) desfase(s) de documentacion (ver $log)" -ForegroundColor Yellow
  if ($Estricto) { exit 1 }
  exit 0
}
Write-Host "RESULTADO: OK (0 desfases, la documentacion refleja la configuracion real)" -ForegroundColor Green
exit 0
