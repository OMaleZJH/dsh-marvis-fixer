# dns_flush.ps1 - flush the DNS resolver cache on Windows.
param(
  [int]$ProxyPort = 7890,
  [string]$AntigravityExe = ""
)
$ErrorActionPreference = 'SilentlyContinue'

ipconfig /flushdns | Out-Null
Start-Sleep -Milliseconds 500

# Re-resolve google.com to confirm DNS works now
$result = ''
try {
  $ip = (Resolve-DnsName 'www.google.com' -Type A -ErrorAction Stop | Select-Object -First 1).IPAddress
  $result = $ip
} catch { $result = 'resolve-failed' }

$out = [ordered]@{
  ok            = ($result -ne 'resolve-failed')
  dnsFlushed    = $true
  googleResolved = $result
}
Write-Output ($out | ConvertTo-Json -Compress)
