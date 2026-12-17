# 1_alap.ps1 - VIZSGA2: rendszergazda jelszó, két kártya, IP, E: Home lemez, név
# A végén a szerver újraindul.

# ===== VÁLTOZÓK =====
$Nev         = 'VIZSGA2'
$AdminJelszo = 'A123456a@'         # a feladat szerint (a laborban maradhat Password123)
$IP          = '10.200.20.1'
$Prefix      = 24
$Betu        = 'E'
$Cimke       = 'Home'
# ====================

Set-TimeZone -Id 'Central Europe Standard Time'

# Rendszergazda jelszava
Set-LocalUser -Name 'Administrator' -Password (ConvertTo-SecureString $AdminJelszo -AsPlainText -Force)

# Két kártya: a külső DHCP-től kap címet (Default Switch), a belsőnek még nincs címe (169.254...)
Get-NetIPAddress -AddressFamily IPv4 | Select-Object InterfaceAlias, IPAddress, PrefixOrigin
$Kulso = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object PrefixOrigin -eq 'Dhcp').InterfaceAlias
$Belso = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -like '169.254*').InterfaceAlias
Rename-NetAdapter -Name $Kulso -NewName 'Kulso'
Rename-NetAdapter -Name $Belso -NewName 'Belso'

# Belső kártya: statikus IP, DNS saját maga; a külső cím ne kerüljön a DNS-be
New-NetIPAddress -InterfaceAlias 'Belso' -IPAddress $IP -PrefixLength $Prefix
Set-DnsClientServerAddress -InterfaceAlias 'Belso' -ServerAddresses 127.0.0.1
Set-DnsClient -InterfaceAlias 'Kulso' -RegisterThisConnectionsAddress $false

# Új lemez: E: meghajtó, NTFS, Home kötetcímke
Get-Disk | Where-Object PartitionStyle -eq 'RAW' | Initialize-Disk -PartitionStyle GPT -PassThru |
    New-Partition -DriveLetter $Betu -UseMaximumSize | Format-Volume -FileSystem NTFS -NewFileSystemLabel $Cimke -Confirm:$false

# Név + újraindítás
Rename-Computer -NewName $Nev -Force -Restart
