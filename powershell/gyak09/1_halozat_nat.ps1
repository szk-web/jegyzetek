# 1_halozat_nat.ps1 - GW-DC-01: két kártya, belső IP, NAT, név
# A végén a szerver újraindul.

# ===== VÁLTOZÓK =====
$KulsoNev = 'Kulso_HALO'
$BelsoNev = 'Belso_HALO'
$IP       = '172.20.0.1'
$Prefix   = 24
$DNS      = '127.0.0.1'
$NatNev   = 'BelsoNAT'
$Halozat  = '172.20.0.0/24'
$Nev      = 'GW-DC-01'
# ====================

# A két kártya azonosítása: a külső DHCP-től kapott címet, a belsőnek még nincs címe (169.254...)
Get-NetIPAddress -AddressFamily IPv4 | Select-Object InterfaceAlias, IPAddress, PrefixOrigin
$Kulso = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object PrefixOrigin -eq 'Dhcp').InterfaceAlias
$Belso = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -like '169.254*').InterfaceAlias

# Átnevezés
Rename-NetAdapter -Name $Kulso -NewName $KulsoNev
Rename-NetAdapter -Name $Belso -NewName $BelsoNev

# Kulso_HALO marad DHCP-n, Belso_HALO statikus címet kap
New-NetIPAddress -InterfaceAlias $BelsoNev -IPAddress $IP -PrefixLength $Prefix
Set-DnsClientServerAddress -InterfaceAlias $BelsoNev -ServerAddresses $DNS
Set-DnsClient -InterfaceAlias $KulsoNev -RegisterThisConnectionsAddress $false   # a külső cím ne kerüljön a DNS-be
Set-TimeZone -Id 'Central Europe Standard Time'

# Útválasztás (Routing) + NAT a belső alhálózatnak
Install-WindowsFeature -Name Routing -IncludeManagementTools
New-NetNat -Name $NatNev -InternalIPInterfaceAddressPrefix $Halozat
Set-NetIPInterface -InterfaceAlias $BelsoNev -Forwarding Enabled                 # csomagtovábbítás a két kártya között
Set-NetIPInterface -InterfaceAlias $KulsoNev -Forwarding Enabled

# Név + újraindítás
Rename-Computer -NewName $Nev -Force -Restart
