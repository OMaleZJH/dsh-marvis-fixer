# antigravity_repatch.ps1 - detect and re-apply the Antigravity region-check
# bypass (hasValidAuth=true) patch if an app auto-update stripped it.
#
# Ships its own Python patcher under scripts/patchlib so no external repo is
# required on the user's machine.
param(
  [int]$ProxyPort = 7890,
  [string]$AntigravityExe = ""
)
$ErrorActionPreference = 'SilentlyContinue'

$mgr = "$env:LOCALAPPDATA\Programs\antigravity\resources\bin\language_server.exe"
if (-not (Test-Path $mgr)) {
  $out = [ordered]@{ ok = $false; error = "language_server.exe not found at $mgr" }
  Write-Output ($out | ConvertTo-Json -Compress)
  exit 0
}

# Resolve a usable Python (prefer bundled DSH runtime, then PATH)
$py = $env:DSH_PYTHON
if (-not $py) {
  $candidate = "$env:USERPROFILE\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe"
  if (Test-Path $candidate) { $py = $candidate }
}
if (-not $py) {
  $cmd = Get-Command python -ErrorAction SilentlyContinue
  if ($cmd) { $py = $cmd.Source }
}
if (-not $py) {
  $out = [ordered]@{ ok = $false; error = 'No Python interpreter found for patch check.' }
  Write-Output ($out | ConvertTo-Json -Compress)
  exit 0
}

$patchScript = Join-Path $PSScriptRoot 'patchlib\repatch.py'
if (-not (Test-Path $patchScript)) {
  $out = [ordered]@{ ok = $false; error = "patchlib/repatch.py missing from plugin package." }
  Write-Output ($out | ConvertTo-Json -Compress)
  exit 0
}

# Close Antigravity so the binary is not locked before patching
Get-Process | Where-Object { $_.ProcessName -match 'antigravity|language_server' } | ForEach-Object {
  taskkill /PID $_.Id /F /T 2>&1 | Out-Null
}
Start-Sleep -Seconds 3

$raw = & $py $patchScript $mgr 2>&1
$status = 'unknown'
if ($raw -match 'ALREADY_PATCHED') { $status = 'already_patched' }
elseif ($raw -match 'PATCHED_OK') { $status = 'patched' }
elseif ($raw -match 'FAILED') { $status = 'failed' }

$out = [ordered]@{
  ok     = ($status -eq 'patched' -or $status -eq 'already_patched')
  status = $status
  detail = ($raw -join ' ')
  note   = 'Relaunch Antigravity via antigravity_proxy after patching.'
}
Write-Output ($out | ConvertTo-Json -Compress)
