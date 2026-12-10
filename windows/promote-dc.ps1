#Requires -RunAsAdministrator
# Fase 2: instala AD DS + DNS e promove a floresta lab.local. Reinicia ao final.
$ErrorActionPreference = 'Stop'

$Domain = 'lab.local'
$Netbios = 'LAB'
$DsrmPlain = 'Lab@DSRM2026'

Write-Host '== Instalando recursos AD DS/DNS =='
Install-WindowsFeature AD-Domain-Services, DNS, RSAT-AD-PowerShell, RSAT-DNS-Server -IncludeManagementTools |
  Out-Null

Write-Host "== Promovendo floresta $Domain =="
$dsrm = ConvertTo-SecureString $DsrmPlain -AsPlainText -Force
Install-ADDSForest `
  -DomainName $Domain `
  -DomainNetbiosName $Netbios `
  -InstallDns `
  -SafeModeAdministratorPassword $dsrm `
  -Force `
  -NoRebootOnCompletion

Write-Host 'Reiniciando para concluir a promoção...'
Restart-Computer -Force
