# chrome_proxy.ps1 - relaunch Google Chrome with an explicit mixed proxy so a
# SwitchyOmega "direct" override or a stale process caching a direct connection
# cannot bypass the proxy. Fixes Google search hanging (often 127.0.0.1 DNS).
param(
  [int]$ProxyPort = 7890,
  [string]$AntigravityExe = ""
)
$ErrorActionPreference = 'SilentlyContinue'
$log = @()

$chrome = @(
  "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe",
  "C:\Program Files\Google\Chrome\Application\chrome.exe",
  "C:\Program Files (x86)\Google\Chrome\Application\chrome.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $chrome) {
  $out = [ordered]@{ ok = $false; error = 'Chrome not found in standard paths.' }
  Write-Output ($out | ConvertTo-Json -Compress)
  exit 0
}

# Close existing Chrome so the next launch starts with a clean proxy view
$before = (Get-Process chrome -ErrorAction SilentlyContinue).Count
Get-Process chrome -ErrorAction SilentlyContinue | ForEach-Object {
  $_.CloseMainWindow() | Out-Null
}
Start-Sleep -Seconds 2
Get-Process chrome -ErrorAction SilentlyContinue | ForEach-Object { taskkill /IM chrome.exe /F /T 2>&1 | Out-Null }
Start-Sleep -Seconds 2
$after = (Get-Process chrome -ErrorAction SilentlyContinue).Count
$log += @{ action = 'closeChrome'; before = $before; after = $after }

# Launch with --proxy-server (highest precedence over extensions)
Start-Process -FilePath 'cmd.exe' -ArgumentList "/c start `"ChromeFixer`" `"$chrome`" --proxy-server=`"http://127.0.0.1:$ProxyPort`""
Start-Sleep -Seconds 8
$count = (Get-Process chrome -ErrorAction SilentlyContinue).Count
$log += @{ action = 'launchChrome'; proxy = "http://127.0.0.1:$ProxyPort"; running = $count }

$out = [ordered]@{
  ok          = ($count -gt 0)
  chromeExe   = $chrome
  proxy       = "http://127.0.0.1:$ProxyPort"
  runningProcesses = $count
  steps       = $log
  note        = 'Chrome relaunched with forced proxy. Re-run google.com to confirm.'
}
Write-Output ($out | ConvertTo-Json -Compress)
