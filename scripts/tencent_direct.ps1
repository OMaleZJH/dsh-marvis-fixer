# tencent_direct.ps1 - disable WinINET system proxy + clear proxy env vars
# so Tencent apps (Marvis / QQ) connect directly and avoid IP risk-control.
param(
  [int]$ProxyPort = 7890,
  [string]$AntigravityExe = ""
)
$ErrorActionPreference = 'SilentlyContinue'
$log = @()

$before = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings').ProxyEnable

# 1. Disable WinINET system proxy
Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name ProxyEnable -Value 0
& "$env:WINDIR\System32\rundll32.exe" user32.dll,UpdatePerUserSystemParameters
Start-Sleep -Milliseconds 300
$after = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings').ProxyEnable
$log += @{ action = 'systemProxy'; before = $before; after = $after }

# 2. Clear user-level HTTP(S)_PROXY / ALL_PROXY env vars
foreach ($n in @('HTTP_PROXY', 'HTTPS_PROXY', 'ALL_PROXY', 'http_proxy', 'https_proxy')) {
  $had = [Environment]::GetEnvironmentVariable($n, 'User')
  if ($had) {
    [Environment]::SetEnvironmentVariable($n, $null, 'User')
    $log += @{ action = 'envClear'; name = $n; cleared = $true }
  }
}

# 3. Flush DNS so stale proxy-time records are dropped
ipconfig /flushdns | Out-Null
$log += @{ action = 'flushdns'; done = $true }

$out = [ordered]@{
  ok           = ($after -eq 0)
  systemProxy  = $after
  steps        = $log
  note         = 'WinINET proxy disabled and env proxy cleared. Relaunch Marvis to pick up a clean direct connection.'
}
Write-Output ($out | ConvertTo-Json -Compress)
