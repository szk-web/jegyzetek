# 3_dhcp_foglalas.ps1 - DHCP: hatókör, kizárás, foglalás, engedélyezés

# ===== VÁLTOZÓK =====
$Hatokor     = 'Belso_Halozat'
$Halozat     = '172.20.0.0'
$Elso        = '172.20.0.50'
$Utolso      = '172.20.0.150'
$Maszk       = '255.255.255.0'
$Berlet      = '08:00:00'
$Atjaro      = '172.20.0.1'
$DNS         = '172.20.0.1'
$KizarElso   = '172.20.0.100'
$KizarUtolso = '172.20.0.110'
$FoglalIP    = '172.20.0.60'
$MAC         = '00-15-5D-01-02-03'
$FoglalNev   = 'HalozatiNyomtato'
$DC          = 'gw-dc-01.biztonsag.local'
$DCIP        = '172.20.0.1'
# ====================

Install-WindowsFeature -Name DHCP -IncludeManagementTools
Add-DhcpServerSecurityGroup
Add-DhcpServerInDC -DnsName $DC -IPAddress $DCIP                          # szerver engedélyezése az AD-ben

Add-DhcpServerv4Scope -Name $Hatokor -StartRange $Elso -EndRange $Utolso -SubnetMask $Maszk -LeaseDuration $Berlet -State Active
Set-DhcpServerv4OptionValue -ScopeId $Halozat -Router $Atjaro -DnsServer $DNS
Add-DhcpServerv4ExclusionRange -ScopeId $Halozat -StartRange $KizarElso -EndRange $KizarUtolso
Add-DhcpServerv4Reservation -ScopeId $Halozat -IPAddress $FoglalIP -ClientId $MAC -Name $FoglalNev
Restart-Service -Name DHCPServer

# Ellenőrzés
Get-DhcpServerInDC
Get-DhcpServerv4Scope | Select-Object Name, ScopeId, StartRange, EndRange, LeaseDuration, State
Get-DhcpServerv4ExclusionRange -ScopeId $Halozat
Get-DhcpServerv4Reservation -ScopeId $Halozat
