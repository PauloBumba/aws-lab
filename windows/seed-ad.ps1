#Requires -RunAsAdministrator
# Fase 3: popula o AD (OUs, usuários, grupos), forwarder DNS e RDP.
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$Root = (Get-ADDomain).DistinguishedName

function Ensure-OU([string]$Name, [string]$Parent) {
  $dn = "OU=$Name,$Parent"
  if (-not (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$dn'" -ErrorAction SilentlyContinue)) {
    New-ADOrganizationalUnit -Name $Name -Path $Parent -ProtectedFromAccidentalDeletion $false
  }
  return $dn
}

$Lab       = Ensure-OU 'Lab'       $Root
$OUUsers   = Ensure-OU 'Users'     $Lab
$OUGroups  = Ensure-OU 'Groups'    $Lab
$OUComp    = Ensure-OU 'Computers' $Lab
$OUServers = Ensure-OU 'Servers'   $OUComp

$UserPass = ConvertTo-SecureString 'Lab@User2026' -AsPlainText -Force
foreach ($u in @('alice', 'bob')) {
  if (-not (Get-ADUser -Filter "SamAccountName -eq '$u'" -ErrorAction SilentlyContinue)) {
    New-ADUser -Name $u -SamAccountName $u -UserPrincipalName "$u@lab.local" `
      -Path $OUUsers -AccountPassword $UserPass -Enabled $true `
      -PasswordNeverExpires $true -ChangePasswordAtLogon $false
    Write-Host "Usuário criado: $u"
  }
}

foreach ($g in @('Lab-Users', 'Lab-Admins')) {
  if (-not (Get-ADGroup -Filter "SamAccountName -eq '$g'" -ErrorAction SilentlyContinue)) {
    New-ADGroup -Name $g -SamAccountName $g -GroupScope Global -GroupCategory Security -Path $OUGroups
    Write-Host "Grupo criado: $g"
  }
}
Add-ADGroupMember -Identity 'Lab-Users' -Members alice, bob
Add-ADGroupMember -Identity 'Lab-Admins' -Members alice

Write-Host '== Forwarder DNS =='
Set-DnsServerForwarder -IPAddress 192.168.122.1

Write-Host '== RDP =='
Set-ItemProperty 'HKLM:\System\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
Enable-NetFirewallRule -DisplayGroup 'Remote Desktop'
try {
  Add-ADGroupMember -Identity 'Remote Desktop Users' -Members alice
} catch {
  net localgroup 'Remote Desktop Users' alice /add | Out-Null
}

Write-Host '== Resumo =='
Get-ADUser -Filter 'Name -eq "alice" -or Name -eq "bob"' -Properties Enabled |
  Select-Object SamAccountName, Enabled, DistinguishedName | Format-Table -AutoSize
Get-ADGroupMember 'Lab-Users' | Select-Object name | Format-Table -AutoSize
Get-DnsServerForwarder | Select-Object IPAddress | Format-Table -AutoSize
Write-Host 'SEED_OK'
