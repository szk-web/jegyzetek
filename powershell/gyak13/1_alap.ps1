# 1_alap.ps1 - szerver: IP, IPv6 ki, név | szerepkörök, tartomány (1-2. pont)

# ===== 1. rész: IP, DNS, IPv6, gépnév =====
$GepNev = 'AK-DC01'                                  # a szerver új neve
$IP     = '192.168.30.10'                            # a szerver címe
$Prefix = 24                                         # 255.255.255.0
$Atjaro = '192.168.30.1'                             # átjáró (a gazdagép)
$DNS    = '127.0.0.1'                                # szerveren saját maga
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name               # az élő kártya neve
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix -DefaultGateway $Atjaro  # IP + átjáró
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses $DNS                              # DNS-szerver
Disable-NetAdapterBinding -Name $Adapter -ComponentID ms_tcpip6                                        # IPv6 ki
Rename-Computer -NewName $GepNev -Force -Restart                                                       # gépnév + újraindítás (utolsó!)

# ===== 2. rész: szerepkörök, tartomány =====
$Domain      = 'aranykalasz.local'                   # a tartomány neve
$NetBios     = 'ARANYKALASZ'                         # rövid (NetBIOS) név
$DsrmJelszo  = 'Aranykalasz1!'                       # helyreállítási (DSRM) jelszó
$Szerepkorok = 'AD-Domain-Services', 'DNS', 'GPMC', 'DHCP', 'FS-Resource-Manager'   # minden, ami a feladathoz kell
Install-WindowsFeature -Name $Szerepkorok -IncludeManagementTools                     # szerepkörök telepítése
Install-ADDSForest -DomainName $Domain -DomainNetbiosName $NetBios -InstallDns -Force -ForestMode Win2025 -DomainMode Win2025 `
    -SafeModeAdministratorPassword (ConvertTo-SecureString $DsrmJelszo -AsPlainText -Force)   # legmagasabb szint; a végén újraindul
