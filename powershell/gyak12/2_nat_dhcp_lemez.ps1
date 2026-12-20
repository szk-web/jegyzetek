# 2_nat_dhcp_lemez.ps1 - NAT + DNS-továbbító | DHCP hatókör | új lemez E: (3-5. pont)

# ===== VÁLTOZÓK =====
$Kulso     = 'KULSO'                                 # az internet felé néző kártya
$Belso     = 'BELSO'                                 # a belső hálózat kártyája
$NatHalo   = '10.10.0.0/24'                          # a belső alhálózat a NAT-nak
$NatNev    = 'NAT'                                   # a NAT neve
$Tovabbito = '8.8.8.8'                               # DNS-továbbító
$Hatokor   = 'Belso'                                 # a hatókör neve
$Halozat   = '10.10.0.0'                             # a hálózat címe (ScopeId)
$Elso      = '10.10.0.50'                            # első kiosztható cím
$Utolso    = '10.10.0.99'                            # utolsó kiosztható cím
$Maszk     = '255.255.255.0'                         # maszk
$Atjaro    = '10.10.0.1'                             # átjáró: a szerver (NAT)
$DNS       = '10.10.0.1'                             # DNS-szerver: a szerver
$Domain    = 'keknyil.local'                         # tartománynév a klienseknek
$Szerver   = 'KN-DC01.keknyil.local'                 # a DHCP-szerver teljes neve
$SzerverIP = '10.10.0.1'                             # ...és címe
$Meret     = 20GB                                    # erről a méretről ismerjük fel az új lemezt
$Betu      = 'E'                                     # meghajtóbetű
$Cimke     = 'HOME'                                  # kötetcímke
# ====================

# 3) NAT és DNS-továbbító
New-NetNat -Name $NatNev -InternalIPInterfaceAddressPrefix $NatHalo                   # NAT a belső hálózatnak
Set-NetIPInterface -InterfaceAlias $Belso -Forwarding Enabled                         # továbbítás be a belső kártyán
Set-NetIPInterface -InterfaceAlias $Kulso -Forwarding Enabled                         # ...és a külsőn
Add-DnsServerForwarder -IPAddress $Tovabbito                                          # külső nevek feloldása

# 4) DHCP
Add-DhcpServerv4Scope -Name $Hatokor -StartRange $Elso -EndRange $Utolso -SubnetMask $Maszk -State Active   # hatókör, azonnal aktív
Set-DhcpServerv4OptionValue -ScopeId $Halozat -Router $Atjaro -DnsServer $DNS                             # átjáró + DNS
Set-DhcpServerv4OptionValue -ScopeId $Halozat -DnsDomain $Domain                                          # tartománynév
Add-DhcpServerInDC -DnsName $Szerver -IPAddress $SzerverIP                                                # engedélyezés az AD-ben
Add-DhcpServerSecurityGroup                                                                               # DHCP-csoportok
Restart-Service -Name DHCPServer                                                                          # újraindítás, hogy érvényesüljön

# 5) Új lemez
Get-Disk | Where-Object Size -eq $Meret | Initialize-Disk -PartitionStyle GPT -PassThru |
    New-Partition -DriveLetter $Betu -UseMaximumSize | Format-Volume -FileSystem NTFS -NewFileSystemLabel $Cimke -Confirm:$false   # inicializálás, partíció, formázás

# Ellenőrzés
Get-NetNat | Select-Object Name, InternalIPInterfaceAddressPrefix, Active             # NAT, Active True
Resolve-DnsName bme.hu                                                                # külső név feloldása (továbbító)
Get-DhcpServerv4Scope | Select-Object Name, ScopeId, StartRange, EndRange, State      # hatókör
Get-DhcpServerv4OptionValue -ScopeId $Halozat | Select-Object Name, Value             # beállítások
Get-DhcpServerInDC                                                                    # engedélyezve az AD-ben
Get-Volume -DriveLetter $Betu                                                         # E: HOME, NTFS
