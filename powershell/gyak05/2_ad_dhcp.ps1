# 2_ad_dhcp.ps1 - VIZSGA.LOCAL (Windows 2012 R2 szint), DHCP, fájlszerver
# Két rész: az 1. rész végén a szerver újraindul.

# ===== 1. rész: AD DS + DNS, új tartomány =====
$Domain  = 'VIZSGA.LOCAL'
$NetBios = 'VIZSGA'
$Jelszo  = 'A123456a@'             # helyreállító mód (DSRM) jelszava
$Szint   = 'Win2012R2'             # a feladat szerint; Server 2025-ön NEM támogatott -> laborban: 'WinThreshold'

Install-WindowsFeature -Name AD-Domain-Services, DNS -IncludeManagementTools
# Az adatbázis, a naplók és a SYSVOL az alapértelmezett helyükön maradnak (C:\Windows\NTDS, C:\Windows\SYSVOL)
Install-ADDSForest -DomainName $Domain -DomainNetbiosName $NetBios -ForestMode $Szint -DomainMode $Szint -InstallDns -Force `
    -SafeModeAdministratorPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force)

# ===== 2. rész: DHCP + fájlszerver (újraindulás után, VIZSGA\Administrator) =====
$DC          = 'vizsga2.vizsga.local'
$DCIP        = '10.200.20.1'
$Hatokor     = 'Belso halozat'
$Halozat     = '10.200.20.0'
$Elso        = '10.200.20.100'
$Utolso      = '10.200.20.150'
$KizarElso   = '10.200.20.120'
$KizarUtolso = '10.200.20.130'
$Atjaro      = '10.200.20.1'       # a szerver a NAT-átjáró (7. szkript)
$DNS         = '10.200.20.1'

# Fájl- és tárolási szolgáltatások: fájlkiszolgáló
Install-WindowsFeature -Name FS-FileServer -IncludeManagementTools

# DHCP
Install-WindowsFeature -Name DHCP -IncludeManagementTools
Add-DhcpServerSecurityGroup
Add-DhcpServerInDC -DnsName $DC -IPAddress $DCIP
Add-DhcpServerv4Scope -Name $Hatokor -StartRange $Elso -EndRange $Utolso -SubnetMask 255.255.255.0 -State Active
Add-DhcpServerv4ExclusionRange -ScopeId $Halozat -StartRange $KizarElso -EndRange $KizarUtolso
Set-DhcpServerv4OptionValue -ScopeId $Halozat -Router $Atjaro -DnsServer $DNS
Restart-Service -Name DHCPServer

# Ellenőrzés
Get-ADForest | Select-Object Name, ForestMode | Format-List
Get-ADDomain | Select-Object DNSRoot, NetBIOSName, DomainMode | Format-List
Get-DhcpServerv4Scope | Select-Object Name, ScopeId, StartRange, EndRange, State | Format-List
Get-DhcpServerv4ExclusionRange -ScopeId $Halozat | Format-List
Get-WindowsFeature FS-FileServer | Select-Object Name, InstallState | Format-List
