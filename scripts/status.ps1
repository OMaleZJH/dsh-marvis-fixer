# status.ps1 - report system proxy, env-proxy vars, DNS, and proxy-core listening state.
param(
  [int]$ProxyPort = 7890,
  [string]$AntigravityExe = ""
)
$ErrorActionPreference = 'SilentlyContinue'

$wininet = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$envProxy = [Environment]::GetEnvironmentVariable('HTTP_PROXY', 'User')

$proxyPortOpen = $false
$proxyCore = $null
try {
  $conn = Get-NetTCPConnection -LocalPort $ProxyPort -State Listen -ErrorAction Stop | Select-Object -First 1
  if ($conn) {
    $proxyPortOpen = $true
    $proc = Get-Process -Id $conn.OwningProcess -ErrorAction SilentlyContinue
    if ($proc) { $proxyCore = "$($proc.ProcessName) (PID $($proc.Id))" }
  }
} catch {}

$dnsSample = $null
try { $ip = (Resolve-DnsName 'www.google.com' -ErrorAction Stop -Type A | Select-Object -First 1).IPAddress; $dnsSample = $ip } catch { $dnsSample = 'resolve-failed' }

$out = [ordered]@{
  systemProxyEnabled = [bool]$wininet.ProxyEnable
  systemProxyServer  = if ($wininet) { $wininet.ProxyServer } else { '' }
  userHttpProxy      = if ($envProxy) { $envProxy } else { '(none)' }
  proxyPortListening = $proxyPortOpen
  proxyCore          = $proxyCore
  googleDns          = $dnsSample
  platform           = $env:OS
}
Write-Output ($out | ConvertTo-Json -Compress)
