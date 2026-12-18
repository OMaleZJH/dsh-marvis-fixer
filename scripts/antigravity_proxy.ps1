# antigravity_proxy.ps1 - relaunch Antigravity via a dedicated launcher that
# injects proxy env vars into the child process only, leaving the Windows system
# proxy untouched (so Tencent apps are not dragged through the proxy).
#
# Reason: Antigravity's Go backend (language_server.exe) ignores WinINET system
# proxy and reads only HTTP(S)_PROXY env vars. A global env var fixes Antigravity
# but breaks Tencent Marvis (IP risk-control). Launching Antigravity from a .bat
# that sets the vars locally isolates the two apps.
param(
  [int]$ProxyPort = 7890,
  [string]$AntigravityExe = ""
)
$ErrorActionPreference = 'SilentlyContinue'
$log = @()

if (-not $AntigravityExe) {
  $AntigravityExe = "$env:LOCALAPPDATA\Programs\antigravity\Antigravity.exe"
}
if (-not (Test-Path $AntigravityExe)) {
  $out = [ordered]@{ ok = $false; error = "Antigravity.exe not found at $AntigravityExe; pass antigravity_exe." }
  Write-Output ($out | ConvertTo-Json -Compress)
  exit 0
}

# 1. Build the dedicated launcher .bat in the running user's Documents folder
$launcher = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'dsh-marvis-fixer\start_antigravity_proxy.bat'
$launcherDir = Split-Path $launcher -Parent
New-Item -ItemType Directory -Force -Path $launcherDir | Out-Null
$noProxy = 'localhost,127.0.0.1,::1,.local,192.168.0.0/16,10.0.0.0/8'
$bat = @"
@echo off
set "HTTP_PROXY=http://127.0.0.1:$ProxyPort"
set "HTTPS_PROXY=http://127.0.0.1:$ProxyPort"
set "ALL_PROXY=http://127.0.0.1:$ProxyPort"
set "http_proxy=http://127.0.0.1:$ProxyPort"
set "https_proxy=http://127.0.0.1:$ProxyPort"
set "NO_PROXY=$noProxy"
set "no_proxy=$noProxy"
start "" "$AntigravityExe"
"@
[System.IO.File]::WriteAllText($launcher, $bat, [System.Text.Encoding]::ASCII)
$log += @{ action = 'launcher'; path = $launcher }

# 2. Stop all Antigravity processes
Get-Process | Where-Object { $_.ProcessName -match 'antigravity|language_server' } | ForEach-Object {
  taskkill /PID $_.Id /F /T 2>&1 | Out-Null
}
Start-Sleep -Seconds 3
$log += @{ action = 'closed'; remaining = ((Get-Process | Where-Object { $_.ProcessName -match 'antigravity|language_server' } | Measure-Object).Count) }

# 3. Launch via a scheduled task running as the current user so it survives
#    the calling tool process and inherits a normal interactive session.
$taskName = 'DshMarvisFixerLaunchAG'
schtasks /Delete /TN $taskName /F 2>&1 | Out-Null
$user = "$env:USERDOMAIN\$env:USERNAME"
schtasks /Create /TN $taskName /TR "`"$launcher`"" /SC ONCE /ST 23:59 /RU $user /F 2>&1 | Out-Null
schtasks /Run /TN $taskName 2>&1 | Out-Null
Start-Sleep -Seconds 12
schtasks /Delete /TN $taskName /F 2>&1 | Out-Null

$count = (Get-Process | Where-Object { $_.ProcessName -match 'antigravity|language_server' } | Measure-Object).Count
$log += @{ action = 'launched'; processes = $count; proxy = "http://127.0.0.1:$ProxyPort" }

$out = [ordered]@{
  ok        = ($count -gt 0)
  launcher  = $launcher
  processes = $count
  proxy     = "http://127.0.0.1:$ProxyPort"
  steps     = $log
  note      = 'Antigravity relaunched with a dedicated proxy. System proxy left untouched.'
}
Write-Output ($out | ConvertTo-Json -Compress)
