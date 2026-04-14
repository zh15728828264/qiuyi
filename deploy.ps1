# ============================================================
#  Hermes WebUI 群聊版 - 一键部署脚本
# ============================================================
param(
  [string]$AgentDir = "F:\hermes-agent",
  [int]$Port = 8787
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# ── 1. Locate target directory ──
$webui = Get-Item "$AgentDir*Webui*" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $webui) {
  # Create deploy directory next to agent
  $deployDir = "$AgentDir-Webui"
  New-Item -ItemType Directory -Path $deployDir -Force | Out-Null
  $webui = Get-Item $deployDir
}
$dst = $webui.FullName
Write-Host "=== Hermes WebUI Deploy ===" -ForegroundColor Cyan
Write-Host "Source:  $scriptDir"
Write-Host "Target:  $dst"
Write-Host "Agent:   $AgentDir"
Write-Host ""

# ── 2. Stop existing server ──
Write-Host "[1/4] Stopping existing server..." -ForegroundColor Yellow
Get-Process python -ErrorAction SilentlyContinue | ForEach-Object {
  try {
    $cmd = (Get-CimInstance Win32_Process -Filter "ProcessId=$($_.Id)").CommandLine
    if ($cmd -match 'server\.py') {
      Stop-Process -Id $_.Id -Force
      Write-Host "  Stopped PID $($_.Id)"
    }
  } catch {}
}
Start-Sleep -Seconds 1

# ── 3. Copy files ──
Write-Host "[2/4] Copying files..." -ForegroundColor Yellow
$dirs = @("api", "static", "templates")
foreach ($d in $dirs) {
  $srcSub = Join-Path $scriptDir $d
  $dstSub = Join-Path $dst $d
  if (Test-Path $srcSub) {
    if (-not (Test-Path $dstSub)) { New-Item -ItemType Directory -Path $dstSub -Force | Out-Null }
    Copy-Item "$srcSub\*" $dstSub -Recurse -Force
    Write-Host "  Copied $d\"
  }
}
# Copy root files (server.py, etc.)
Get-ChildItem $scriptDir -File | Where-Object { $_.Extension -in '.py','.html','.yaml','.yml','.json','.txt','.md' } | ForEach-Object {
  Copy-Item $_.FullName $dst -Force
  Write-Host "  Copied $($_.Name)"
}

# ── 4. Verify python ──
Write-Host "[3/4] Checking Python environment..." -ForegroundColor Yellow
$python = "$AgentDir\.venv\Scripts\python.exe"
if (-not (Test-Path $python)) {
  Write-Host "  ERROR: Python not found at $python" -ForegroundColor Red
  Write-Host "  Please set -AgentDir to your hermes-agent installation path"
  exit 1
}
Write-Host "  Python: $python"

# ── 5. Start server ──
Write-Host "[4/4] Starting server..." -ForegroundColor Yellow
Start-Process -FilePath $python `
  -ArgumentList "$dst\server.py" `
  -WorkingDirectory $dst `
  -WindowStyle Hidden `
  -RedirectStandardOutput "$dst\stdout.log" `
  -RedirectStandardError "$dst\stderr.log"

Write-Host ""
Write-Host "Waiting for server to start..." -ForegroundColor Yellow
$ok = $false
for ($i = 0; $i -lt 10; $i++) {
  Start-Sleep -Seconds 1
  try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:$Port" -UseBasicParsing -TimeoutSec 2
    if ($r.StatusCode -eq 200) { $ok = $true; break }
  } catch {}
}

if ($ok) {
  Write-Host ""
  Write-Host "=== Deploy Success ===" -ForegroundColor Green
  Write-Host "URL: http://localhost:$Port"
  Write-Host ""
} else {
  Write-Host "Server may still be starting. Check logs:" -ForegroundColor Yellow
  Write-Host "  Get-Content '$dst\stdout.log' -Tail 30"
}
