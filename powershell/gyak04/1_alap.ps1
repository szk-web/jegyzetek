# 1_alap.ps1 - VIZSGA: rendszergazda jelszó, két kártya, IP, E: HOME lemez, név
# A végén a szerver újraindul.

# ===== VÁLTOZÓK =====
$Nev         = 'VIZSGA'
$AdminJelszo = '123456aA'          # a feladat szerint (a laborban maradhat Password123)
$IP          = '172.16.10.1'
$Prefix      = 24
$Betu        = 'E'
$Cimke       = 'HOME'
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

# Új lemez: E: meghajtó, NTFS, HOME kötetcímke
Get-Disk | Where-Object PartitionStyle -eq 'RAW' | Initialize-Disk -PartitionStyle GPT -PassThru |
    New-Partition -DriveLetter $Betu -UseMaximumSize | Format-Volume -FileSystem NTFS -NewFileSystemLabel $Cimke -Confirm:$false

# Név + újraindítás
Rename-Computer -NewName $Nev -Force -Restart
