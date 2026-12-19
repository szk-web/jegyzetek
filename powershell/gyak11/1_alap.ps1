# 1_alap.ps1 - szerver: időzóna, IP, név | AD DS, tartomány (1-2. pont)

# ===== 1. rész: időzóna, IP, gépnév =====
$GepNev = 'ZK-DC01'                             # a szerver új neve
$IP     = '172.16.5.10'                         # a szerver címe
$Prefix = 24                                    # 255.255.255.0
$Atjaro = '172.16.5.1'                          # átjáró (a gazdagép)
$DNS    = '127.0.0.1'                           # szerveren saját maga
Set-TimeZone -Id 'Central Europe Standard Time'                                     # közép-európai idő
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix -DefaultGateway $Atjaro
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses $DNS
Rename-Computer -NewName $GepNev -Force -Restart                                    # újraindul

# ===== 2. rész: szerepkörök, tartomány =====
$Domain      = 'zoldkert.local'
$NetBios     = 'ZOLDKERT'
$DsrmJelszo  = 'Zoldkert123!'                   # DSRM jelszó
$Szerepkorok = 'AD-Domain-Services', 'DNS', 'GPMC', 'DHCP', 'FS-Resource-Manager', 'Web-Server'   # minden, ami a feladathoz kell
Install-WindowsFeature -Name $Szerepkorok -IncludeManagementTools
Install-ADDSForest -DomainName $Domain -DomainNetbiosName $NetBios -InstallDns -Force `
    -SafeModeAdministratorPassword (ConvertTo-SecureString $DsrmJelszo -AsPlainText -Force)
