# 2_dns_dhcp.ps1 - fordított zóna + PTR, A, CNAME | DHCP hatókör, kizárás, beállítások | foglalás (3-6. pont)

# ===== 1. rész: DNS és DHCP =====
$Domain     = 'zoldkert.local'
$Szerver    = 'ZK-DC01.zoldkert.local'          # a szerver teljes neve
$SzerverIP  = '172.16.5.10'
$ANev       = 'nyomtato'                        # A rekord: nyomtato.zoldkert.local
$AIP        = '172.16.5.50'
$Cnamek     = 'intranet'                        # CNAME -> a szerver
$Halozat    = '172.16.5.0'                      # a hálózat címe
$ReverzZona = '5.16.172.in-addr.arpa'           # 172.16.5 fordítva
$PtrNev     = '10'                              # a szerver címének utolsó száma
$Hatokor    = 'Iroda'
$Elso       = '172.16.5.100'
$Utolso     = '172.16.5.150'
$Maszk      = '255.255.255.0'
$Atjaro     = '172.16.5.1'
$DNS        = '172.16.5.10'
$KizarElso   = '172.16.5.100'
$KizarUtolso = '172.16.5.105'

# 3-4) DNS
Add-DnsServerPrimaryZone -NetworkID "$Halozat/24" -ReplicationScope Domain                   # fordított zóna
Add-DnsServerResourceRecordPtr -ZoneName $ReverzZona -Name $PtrNev -PtrDomainName $Szerver   # PTR: 10 -> ZK-DC01
Add-DnsServerResourceRecordA -ZoneName $Domain -Name $ANev -IPv4Address $AIP                 # nyomtato -> .50
foreach ($c in $Cnamek) {
    Add-DnsServerResourceRecordCName -ZoneName $Domain -Name $c -HostNameAlias $Szerver      # intranet -> ZK-DC01
}

# 5) DHCP
Add-DhcpServerv4Scope -Name $Hatokor -StartRange $Elso -EndRange $Utolso -SubnetMask $Maszk -State Active
Add-DhcpServerv4ExclusionRange -ScopeId $Halozat -StartRange $KizarElso -EndRange $KizarUtolso
Set-DhcpServerv4OptionValue -ScopeId $Halozat -Router $Atjaro -DnsServer $DNS                # átjáró + DNS
Set-DhcpServerv4OptionValue -ScopeId $Halozat -DnsDomain $Domain                             # tartománynév
Add-DhcpServerInDC -DnsName $Szerver -IPAddress $SzerverIP                                   # engedélyezés az AD-ben
Add-DhcpServerSecurityGroup
Restart-Service -Name DHCPServer

# Ellenőrzés
Get-DnsServerResourceRecord -ZoneName $Domain | Where-Object HostName -in $ANev, $Cnamek | Select-Object HostName, RecordType, RecordData
Resolve-DnsName $SzerverIP
Get-DhcpServerv4Scope | Format-List Name, ScopeId, StartRange, EndRange, State
Get-DhcpServerv4OptionValue -ScopeId $Halozat | Select-Object Name, Value
Get-DhcpServerv4ExclusionRange -ScopeId $Halozat

# ===== 2. rész: 6) foglalás a kliensnek (MAC-cím kötőjelekkel) =====
$Halozat   = '172.16.5.0'
$FoglalIP  = '172.16.5.120'
$MAC       = '00-15-5D-05-01-20'                # a kliens MAC-címe (Get-NetAdapter a kliensen)
$FoglalNev = 'ZK-PC01'
Add-DhcpServerv4Reservation -ScopeId $Halozat -IPAddress $FoglalIP -ClientId $MAC -Name $FoglalNev
Get-DhcpServerv4Reservation -ScopeId $Halozat
