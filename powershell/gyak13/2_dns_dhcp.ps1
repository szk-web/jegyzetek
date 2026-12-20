# 2_dns_dhcp.ps1 - fordított zóna + PTR, A, CNAME | DHCP hatókör, kizárás | foglalás (3-5. pont)

# ===== 1. rész: DNS és DHCP =====
$Domain      = 'aranykalasz.local'                   # a zóna (tartomány) neve
$Szerver     = 'AK-DC01.aranykalasz.local'           # a szerver teljes neve
$ANev        = 'kassza'                              # A rekord: kassza.aranykalasz.local
$AIP         = '192.168.30.40'                       # ...erre a címre mutat
$Cnamek      = 'intranet'                            # CNAME -> a szerver
$NetworkID   = '192.168.30.0/24'                     # a fordított zónához
$ReverzZona  = '30.168.192.in-addr.arpa'             # ugyanez fordítva
$PtrNev      = '10'                                  # a szerver címének utolsó száma (192.168.30.10)
$Hatokor     = 'Uzlet'                               # a hatókör neve
$Halozat     = '192.168.30.0'                        # a hálózat címe (ScopeId)
$Elso        = '192.168.30.100'                      # első kiosztható cím
$Utolso      = '192.168.30.150'                      # utolsó kiosztható cím
$Maszk       = '255.255.255.0'                       # maszk
$Atjaro      = '192.168.30.1'                        # átjáró
$DNS         = '192.168.30.10'                       # DNS-szerver
$SzerverIP   = '192.168.30.10'                       # a DHCP-szerver címe
$KizarElso   = '192.168.30.100'                      # kizárás eleje
$KizarUtolso = '192.168.30.109'                      # kizárás vége
Add-DnsServerResourceRecordA -ZoneName $Domain -Name $ANev -IPv4Address $AIP                  # A rekord
foreach ($c in $Cnamek) {                                                                     # minden aliasra:
    Add-DnsServerResourceRecordCName -ZoneName $Domain -Name $c -HostNameAlias $Szerver       # CNAME -> AK-DC01
}
Add-DnsServerPrimaryZone -NetworkID $NetworkID -ReplicationScope Domain                       # fordított zóna
Add-DnsServerResourceRecordPtr -ZoneName $ReverzZona -Name $PtrNev -PtrDomainName $Szerver    # PTR: 10 -> AK-DC01
Add-DhcpServerv4Scope -Name $Hatokor -StartRange $Elso -EndRange $Utolso -SubnetMask $Maszk -State Active   # hatókör, azonnal aktív
Set-DhcpServerv4OptionValue -ScopeId $Halozat -Router $Atjaro -DnsServer $DNS                             # átjáró + DNS
Set-DhcpServerv4OptionValue -ScopeId $Halozat -DnsDomain $Domain                                          # tartománynév
Add-DhcpServerv4ExclusionRange -ScopeId $Halozat -StartRange $KizarElso -EndRange $KizarUtolso            # kizárás 100-109
Add-DhcpServerInDC -DnsName $Szerver -IPAddress $SzerverIP                                                # engedélyezés az AD-ben
Add-DhcpServerSecurityGroup                                                                               # DHCP-csoportok
Restart-Service -Name DHCPServer                                                                          # újraindítás
Resolve-DnsName "$ANev.$Domain"                                                       # ellenőrzés: 192.168.30.40
Resolve-DnsName "intranet.$Domain"                                                    # CNAME -> AK-DC01
Resolve-DnsName $SzerverIP                                                            # PTR -> AK-DC01.aranykalasz.local
Get-DhcpServerv4OptionValue -ScopeId $Halozat | Select-Object Name, Value             # 003, 006, 015
Get-DhcpServerv4ExclusionRange -ScopeId $Halozat                                      # 100-109

# ===== 2. rész: foglalás (a kliens első indítása után) =====
$Halozat   = '192.168.30.0'                          # a hálózat címe (ScopeId)
Get-DhcpServerv4Lease -ScopeId $Halozat | Select-Object IPAddress, ClientId, HostName  # a kliens MAC-je = ClientId (kötőjelekkel)
$FoglalIP  = '192.168.30.130'                        # fix cím
$MAC       = '00-15-5D-05-01-20'                     # ...ennek a MAC-nek (a fenti ClientId)
$FoglalNev = 'AK-PC01'                               # a foglalás neve
Add-DhcpServerv4Reservation -ScopeId $Halozat -IPAddress $FoglalIP -ClientId $MAC -Name $FoglalNev   # foglalás
Get-DhcpServerv4Reservation -ScopeId $Halozat                                         # ellenőrzés
