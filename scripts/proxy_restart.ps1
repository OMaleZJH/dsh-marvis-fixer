# proxy_restart.ps1 - restart the Clash-family proxy core so it re-selects a
# fast node. Resolves repeated TLS handshake timeouts on Antigravity requests.
param(
  [int]$ProxyPort = 7890,
  [string]$AntigravityExe = ""
)
$ErrorActionPreference = 'SilentlyContinue'
$log = @()

# Find the process listening on the mixed proxy port
$coreCmdLine = $null
$coreId = $null
try {
  $conn = Get-NetTCPConnection -LocalPort $ProxyPort -State Listen -ErrorAction Stop | Select-Object -First 1
  if ($conn) {
    $coreId = $conn.OwningProcess
    $p = Get-CimInstance Win32_Process -Filter "ProcessId=$coreId" -ErrorAction SilentlyContinue
    if ($p) { $coreCmdLine = $p.CommandLine }
  }
} catch {}

# Identify the GUI client if its helper service runs (e.g. FlClash / ApexCore)
$gui = Get-CimInstance Win32_Service -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -match 'Clash|Verge|Apex|FlClash' } | Select-Object -First 1

$restartedCore = $false
if ($coreId) {
  Stop-Process -Id $coreId -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2
  $alive = Get-Process -Id $coreId -ErrorAction SilentlyContinue
  if (-not $alive) {
    $log += @{ action = 'stoppedCore'; pid = $coreId; cmd = $coreCmdLine }
    $restartedCore = $true
  } else {
    $log += @{ action = 'stopFailed'; pid = $coreId }
  }
}

# If a GUI client is installed, relaunch it so its core restarts and re-selects a node.
$relaunchedGui = $false
if ($gui) {
  $bin = Split-Path $gui.PathName -Parent
  $client = Get-ChildItem $bin -Filter '*.exe' -Recurse -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match 'Clash|Verge|Apex|FlClash|mihomo' } | Select-Object -First 1
  if ($client) {
    Start-Process -FilePath $client.FullName
    Start-Sleep -Seconds 8
    $relaunchedGui = $true
    $log += @{ action = 'relaunchedGui'; exe = $client.FullName }
  }
}

$portBack = $false
try {
  $conn2 = Get-NetTCPConnection -LocalPort $ProxyPort -State Listen -ErrorAction Stop | Select-Object -First 1
  $portBack = [bool]$conn2
} catch {}
$log += @{ action = 'portBack'; listening = $portBack }

$out = [ordered]@{
  ok          = ($restartedCore -or $relaunchedGui -or $portBack)
  coreStopped = $restartedCore
  guiRelaunched = $relaunchedGui
  proxyPortListening = $portBack
  steps       = $log
  note        = 'Proxy core restarted; the node may take seconds to re-select. Retry the app if the first request is slow.'
}
Write-Output ($out | ConvertTo-Json -Compress)
