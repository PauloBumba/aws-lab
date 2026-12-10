#Requires -RunAsAdministrator
# Fase 1: prepara a VM para virar DC (DNS local + nome WIN-DC-01) e reinicia.
$ErrorActionPreference = 'Stop'

$cfg = Get-NetIPConfiguration |
  Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
  Select-Object -First 1
if (-not $cfg) { throw 'Nenhum adaptador com gateway encontrado' }

Write-Host "Adaptador: $($cfg.InterfaceAlias) ($($cfg.IPv4Address.IPAddress))"
Set-DnsClientServerAddress -InterfaceIndex $cfg.InterfaceIndex -ServerAddresses '127.0.0.1'

if ((hostname) -ne 'WIN-DC-01') {
  Write-Host 'Renomeando para WIN-DC-01 e reiniciando...'
  Rename-Computer -NewName 'WIN-DC-01' -Force -Restart
} else {
  Write-Host 'Nome já é WIN-DC-01; reiniciando para aplicar DNS.'
  Restart-Computer -Force
}
