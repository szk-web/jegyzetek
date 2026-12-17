# 2_ad_dhcp.ps1 - MODULZARO.LOCAL (legmagasabb szint), AD lomtár, DHCP
# Két rész: az 1. rész végén a szerver újraindul.

# ===== 1. rész: AD DS + DNS, új tartomány =====
$Domain  = 'MODULZARO.LOCAL'
$NetBios = 'MODULZARO'
$Jelszo  = '123456aA'              # helyreállító mód (DSRM) jelszava
$Szint   = 'Win2025'               # legmagasabb működési szint (Server 2022-n: WinThreshold)

Install-WindowsFeature -Name AD-Domain-Services, DNS -IncludeManagementTools
# Az adatbázis, a naplók és a SYSVOL az alapértelmezett helyükön maradnak (C:\Windows\NTDS, C:\Windows\SYSVOL)
Install-ADDSForest -DomainName $Domain -DomainNetbiosName $NetBios -ForestMode $Szint -DomainMode $Szint -InstallDns -Force `
    -SafeModeAdministratorPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force)

# ===== 2. rész: AD lomtár + DHCP (újraindulás után, MODULZARO\Administrator) =====
$Domain   = 'MODULZARO.LOCAL'
$DC       = 'vizsga.modulzaro.local'
$DCIP     = '172.16.10.1'
$Hatokor  = 'Belso halozat'
$Halozat  = '172.16.10.0'
$Elso     = '172.16.10.20'
$Utolso   = '172.16.10.50'
$Kizart   = '172.16.10.44'
$Atjaro   = '172.16.10.1'          # a szerver a NAT-átjáró (5. szkript)
$DNS      = '172.16.10.1'

# AD lomtár (Recycle Bin) bekapcsolása
Enable-ADOptionalFeature -Identity 'Recycle Bin Feature' -Scope ForestOrConfigurationSet -Target $Domain -Confirm:$false

# DHCP
Install-WindowsFeature -Name DHCP -IncludeManagementTools
Add-DhcpServerSecurityGroup
Add-DhcpServerInDC -DnsName $DC -IPAddress $DCIP
Add-DhcpServerv4Scope -Name $Hatokor -StartRange $Elso -EndRange $Utolso -SubnetMask 255.255.255.0 -State Active
Add-DhcpServerv4ExclusionRange -ScopeId $Halozat -StartRange $Kizart -EndRange $Kizart
Set-DhcpServerv4OptionValue -ScopeId $Halozat -Router $Atjaro -DnsServer $DNS
Restart-Service -Name DHCPServer

# Ellenőrzés
Get-ADForest | Select-Object Name, ForestMode | Format-List
Get-ADDomain | Select-Object DNSRoot, NetBIOSName, DomainMode | Format-List
Get-ADOptionalFeature -Filter 'Name -like "Recycle*"' | Select-Object Name, EnabledScopes | Format-List
Get-DhcpServerv4Scope | Select-Object Name, ScopeId, StartRange, EndRange, State | Format-List
Get-DhcpServerv4ExclusionRange -ScopeId $Halozat | Format-List
