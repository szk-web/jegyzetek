# 1_alap.ps1 - szerver: két kártya, IP, név | szerepkörök, tartomány (1-2. pont)

# ===== 1. rész: kártyák, IP, gépnév =====
$GepNev   = 'KN-DC01'                                # a szerver új neve
$IP       = '10.10.0.1'                              # a belső kártya címe
$Prefix   = 24                                       # 255.255.255.0
$DNS      = '127.0.0.1'                              # szerveren saját maga
$KulsoNev = 'KULSO'                                  # az internet felőli kártya új neve
$BelsoNev = 'BELSO'                                  # a belső hálózat kártyájának új neve
Get-NetIPAddress -AddressFamily IPv4 | Select-Object InterfaceAlias, IPAddress, PrefixOrigin                   # előbb nézd meg!
$Kulso = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object PrefixOrigin -eq 'Dhcp').InterfaceAlias         # amelyik DHCP-ről kapott címet
$Belso = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -like '169.254*').InterfaceAlias      # amelyiknek nincs címe
Rename-NetAdapter -Name $Kulso -NewName $KulsoNev                                     # külső átnevezése
Rename-NetAdapter -Name $Belso -NewName $BelsoNev                                     # belső átnevezése
New-NetIPAddress -InterfaceAlias $BelsoNev -IPAddress $IP -PrefixLength $Prefix       # IP a belső kártyára (átjáró nincs)
Set-DnsClientServerAddress -InterfaceAlias $BelsoNev -ServerAddresses $DNS            # DNS-szerver: saját maga
Set-DnsClient -InterfaceAlias $KulsoNev -RegisterThisConnectionsAddress $false        # a külső cím ne kerüljön a DNS-be
Get-NetIPConfiguration | Format-List InterfaceAlias, IPv4Address, DNSServer           # ellenőrzés
Rename-Computer -NewName $GepNev -Force -Restart                                      # gépnév + újraindítás (utolsó!)

# ===== 2. rész: szerepkörök, tartomány =====
$Domain      = 'keknyil.local'                       # a tartomány neve
$NetBios     = 'KEKNYIL'                             # rövid (NetBIOS) név
$DsrmJelszo  = 'Keknyil2026!'                        # helyreállítási (DSRM) jelszó
$Szerepkorok = 'AD-Domain-Services', 'DNS', 'GPMC', 'DHCP', 'FS-Resource-Manager', 'Routing'   # minden, ami a feladathoz kell
Install-WindowsFeature -Name $Szerepkorok -IncludeManagementTools                     # szerepkörök telepítése
Install-ADDSForest -DomainName $Domain -DomainNetbiosName $NetBios -InstallDns -Force -ForestMode Win2025 -DomainMode Win2025 `
    -SafeModeAdministratorPassword (ConvertTo-SecureString $DsrmJelszo -AsPlainText -Force)   # DSRM jelszó; a végén újraindul
