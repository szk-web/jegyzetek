# proba.ps1 - a PowerShell-jegyzet sablonjainak próbája a saját laborgépeiden.
# A GAZDAGÉPEN fusson, rendszergazdai PowerShellben. Nem kérdez semmit, kb. egy óra.
# Mit csinál: leállítja a futó virtuális gépeket, a VIZSGA-SRV és a VIZSGA-KLIENS gépet visszaállítja a 'szuz' ellenőrzőpontra,
# a szervernek ideiglenes lemezeket és egy második kártyát ad, sorban lefuttat bennük minden sablont, és a végén OK / HIBA listát ír.
# Javítás után nem kell az egész: C:\HyperV\proba.ps1 -Csak s07_mappak, 92_szerver  (a gépek mostani állapotában, visszaállítás nélkül)
# Csak a legutóbb kijavított blokkok (pár perc): C:\HyperV\proba.ps1 -Javitas
# Ha megszakadt, onnan folytatja, visszaállítás nélkül: C:\HyperV\proba.ps1 -Innen k01c_tartomanyba
# Ha a kliensen más a felhasználó neve: C:\HyperV\proba.ps1 -KliensNev NEV
param([string[]]$Csak, [switch]$Javitas, [string]$Innen, [string]$KliensNev = 'vizsga', [string]$KliensJelszo = 'Password123')
$SRV = 'VIZSGA-SRV'; $KL = 'VIZSGA-KLIENS'; $SW = 'Vizsga'
$ROOT = 'C:\HyperV'; $LEMEZEK = "$ROOT\proba-lemezek"; $FAJL = "$ROOT\proba-eredmeny.txt"; $JSZ = 'Password123'
$ProgressPreference = 'SilentlyContinue'
if ($Javitas) { $Csak = 's10_rras,s10_rras,95_rras_szerver,95_rras_kliens,s10_nat,97_elo,s16b_tomorites,s16b_alap,s16b_alap,s16b_nelkul,s16c_linkek,s16c_linkek,97_tomorites,s15_tuzfal,92_szerver' }

$SZKRIPT = [ordered]@{}
$SZKRIPT['s01_alap'] = @'
# 01_alap.ps1 - SZERVER vagy KLIENS: időzóna, IP-cím, DNS, gépnév. A végén újraindul.
# ===== VÁLTOZÓK =====
$NEV='ceg-srv'                        # a gép neve
$IP='dhcp'                 # fix cím/maszk (255.255.255.0 = /24) · ha DHCP-től kap címet: 'dhcp'
$ATJARO=''              # átjáró, ha nincs: '' (dhcp-nél nem számít)
$DNS='127.0.0.1'                      # szerveren saját maga · kliensen a szerver címe (dhcp-nél nem számít)
$IDOZONA='Central Europe Standard Time'
$ADMIN_JELSZO='Password123'          # ha a helyi Administrator jelszavát is be kell állítani (a tartomány létrehozása ELŐTT)
#$KARTYA_NEV='Belso'                  # ha a hálózati kártyát át kell nevezni
$BELSO_IP='192.168.50.1/24'           # ha KÉT kártya van (a szerver az útválasztó): a belső kártya címe · az IP ekkor a külső kártyáé ('dhcp')
$BELSO_NEV='BELSO'                   # két kártyánál: a belső kártya új neve
$KULSO_NEV='KULSO'                   # két kártyánál: a külső kártya új neve
#$IPV6_KI='igen'                      # ha az IPv6-ot le kell tiltani
# ===== PARANCSOK - nem kell átírni =====
# [IDOZONA] Időzóna
Set-TimeZone -Id $IDOZONA
# [ADMIN_JELSZO] A rendszergazda jelszava (ebből lesz a tartományi rendszergazdáé)
if ($ADMIN_JELSZO) { Set-LocalUser -Name 'Administrator' -Password (ConvertTo-SecureString $ADMIN_JELSZO -AsPlainText -Force) }
# [-] A kártyák: a külső az, amelyik DHCP-től kapott címet · egy kártyánál az az egy
$KARTYAK = @(Get-NetAdapter | Where-Object Status -eq 'Up' | Sort-Object ifIndex | ForEach-Object Name)
$KULSO = @(Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.PrefixOrigin -eq 'Dhcp' -and $_.InterfaceAlias -in $KARTYAK } | ForEach-Object InterfaceAlias)[0]
if (-not $KULSO) { $KULSO = $KARTYAK[0] }
$BELSO = @($KARTYAK | Where-Object { $_ -ne $KULSO })[0]
function atnevez($Regi, $Uj) { if ($Regi -ne $Uj) { Rename-NetAdapter -Name $Regi -NewName $Uj }; $Uj }
function fixcim($Kartya, $Cim, $Gw) {              # a régi cím és átjáró törlése, utána az új
    $a, $p = $Cim -split '/'
    Remove-NetIPAddress -InterfaceAlias $Kartya -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
    Remove-NetRoute -InterfaceAlias $Kartya -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
    $x = @{}; if ($Gw) { $x.DefaultGateway = $Gw }
    New-NetIPAddress -InterfaceAlias $Kartya -IPAddress $a -PrefixLength $p @x | Out-Null
    Set-DnsClientServerAddress -InterfaceAlias $Kartya -ServerAddresses $DNS
}
# [KARTYA_NEV] A kártya átnevezése
if ($KARTYA_NEV) { $KULSO = atnevez $KULSO $KARTYA_NEV }
# [BELSO_IP BELSO_NEV KULSO_NEV] Két kártya: új nevek, a belső fix címet kap átjáró nélkül, a külső címe nem kerül a DNS-be
if ($BELSO_IP) {
    if ($BELSO_NEV) { $BELSO = atnevez $BELSO $BELSO_NEV }
    if ($KULSO_NEV) { $KULSO = atnevez $KULSO $KULSO_NEV }
    fixcim $BELSO $BELSO_IP ''
    Set-DnsClient -InterfaceAlias $KULSO -RegisterThisConnectionsAddress $false
}
# [IP ATJARO DNS] A kártya címe (két kártyánál a külsőé)
if ($IP -ne 'dhcp') { fixcim $KULSO $IP $ATJARO }
else {
    if ((Get-NetIPInterface -InterfaceAlias $KULSO -AddressFamily IPv4).Dhcp -eq 'Disabled') {      # eddig fix címe volt
        Remove-NetIPAddress -InterfaceAlias $KULSO -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
        Remove-NetRoute -InterfaceAlias $KULSO -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
    }
    Set-NetIPInterface -InterfaceAlias $KULSO -Dhcp Enabled
    Set-DnsClientServerAddress -InterfaceAlias $KULSO -ResetServerAddresses
    if (-not $BELSO_IP) { ipconfig /renew | Out-Null }
}
# [IPV6_KI] IPv6 kikapcsolása minden kártyán
if ($IPV6_KI) { Get-NetAdapter | ForEach-Object { Disable-NetAdapterBinding -Name $_.Name -ComponentID ms_tcpip6 } }
# [-] Ellenőrzés, utána gépnév és újraindítás
'== ELLENORZES =='
Start-Sleep 5
Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -ne '127.0.0.1' | Format-Table InterfaceAlias, IPAddress, PrefixLength, PrefixOrigin -AutoSize
Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Format-Table InterfaceAlias, NextHop -AutoSize
Get-DnsClientServerAddress -AddressFamily IPv4 | Where-Object ServerAddresses | Format-Table InterfaceAlias, ServerAddresses -AutoSize
(Get-TimeZone).Id
if ($env:COMPUTERNAME -ne $NEV) { Rename-Computer -NewName $NEV -Force -WarningAction SilentlyContinue }
"Ujraindul 15 masodperc mulva. Utana: hostname -> $NEV"
Start-Sleep 15
Restart-Computer -Force
'@
$SZKRIPT['k01_alap'] = @'
# 01_alap.ps1 - SZERVER vagy KLIENS: időzóna, IP-cím, DNS, gépnév. A végén újraindul.
# ===== VÁLTOZÓK =====
$NEV='KLIENS-01'                        # a gép neve
$IP='192.168.50.10/24'                 # fix cím/maszk (255.255.255.0 = /24) · ha DHCP-től kap címet: 'dhcp'
$ATJARO='192.168.50.1'              # átjáró, ha nincs: '' (dhcp-nél nem számít)
$DNS='192.168.50.1'                      # szerveren saját maga · kliensen a szerver címe (dhcp-nél nem számít)
$IDOZONA='Central Europe Standard Time'
#$ADMIN_JELSZO='Password123'          # ha a helyi Administrator jelszavát is be kell állítani (a tartomány létrehozása ELŐTT)
$KARTYA_NEV='Halo'                  # ha a hálózati kártyát át kell nevezni
#$BELSO_IP='172.16.10.1/24'           # ha KÉT kártya van (a szerver az útválasztó): a belső kártya címe · az IP ekkor a külső kártyáé ('dhcp')
#$BELSO_NEV='BELSO'                   # két kártyánál: a belső kártya új neve
#$KULSO_NEV='KULSO'                   # két kártyánál: a külső kártya új neve
$IPV6_KI='igen'                      # ha az IPv6-ot le kell tiltani
# ===== PARANCSOK - nem kell átírni =====
# [IDOZONA] Időzóna
Set-TimeZone -Id $IDOZONA
# [ADMIN_JELSZO] A rendszergazda jelszava (ebből lesz a tartományi rendszergazdáé)
if ($ADMIN_JELSZO) { Set-LocalUser -Name 'Administrator' -Password (ConvertTo-SecureString $ADMIN_JELSZO -AsPlainText -Force) }
# [-] A kártyák: a külső az, amelyik DHCP-től kapott címet · egy kártyánál az az egy
$KARTYAK = @(Get-NetAdapter | Where-Object Status -eq 'Up' | Sort-Object ifIndex | ForEach-Object Name)
$KULSO = @(Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.PrefixOrigin -eq 'Dhcp' -and $_.InterfaceAlias -in $KARTYAK } | ForEach-Object InterfaceAlias)[0]
if (-not $KULSO) { $KULSO = $KARTYAK[0] }
$BELSO = @($KARTYAK | Where-Object { $_ -ne $KULSO })[0]
function atnevez($Regi, $Uj) { if ($Regi -ne $Uj) { Rename-NetAdapter -Name $Regi -NewName $Uj }; $Uj }
function fixcim($Kartya, $Cim, $Gw) {              # a régi cím és átjáró törlése, utána az új
    $a, $p = $Cim -split '/'
    Remove-NetIPAddress -InterfaceAlias $Kartya -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
    Remove-NetRoute -InterfaceAlias $Kartya -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
    $x = @{}; if ($Gw) { $x.DefaultGateway = $Gw }
    New-NetIPAddress -InterfaceAlias $Kartya -IPAddress $a -PrefixLength $p @x | Out-Null
    Set-DnsClientServerAddress -InterfaceAlias $Kartya -ServerAddresses $DNS
}
# [KARTYA_NEV] A kártya átnevezése
if ($KARTYA_NEV) { $KULSO = atnevez $KULSO $KARTYA_NEV }
# [BELSO_IP BELSO_NEV KULSO_NEV] Két kártya: új nevek, a belső fix címet kap átjáró nélkül, a külső címe nem kerül a DNS-be
if ($BELSO_IP) {
    if ($BELSO_NEV) { $BELSO = atnevez $BELSO $BELSO_NEV }
    if ($KULSO_NEV) { $KULSO = atnevez $KULSO $KULSO_NEV }
    fixcim $BELSO $BELSO_IP ''
    Set-DnsClient -InterfaceAlias $KULSO -RegisterThisConnectionsAddress $false
}
# [IP ATJARO DNS] A kártya címe (két kártyánál a külsőé)
if ($IP -ne 'dhcp') { fixcim $KULSO $IP $ATJARO }
else {
    if ((Get-NetIPInterface -InterfaceAlias $KULSO -AddressFamily IPv4).Dhcp -eq 'Disabled') {      # eddig fix címe volt
        Remove-NetIPAddress -InterfaceAlias $KULSO -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
        Remove-NetRoute -InterfaceAlias $KULSO -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
    }
    Set-NetIPInterface -InterfaceAlias $KULSO -Dhcp Enabled
    Set-DnsClientServerAddress -InterfaceAlias $KULSO -ResetServerAddresses
    if (-not $BELSO_IP) { ipconfig /renew | Out-Null }
}
# [IPV6_KI] IPv6 kikapcsolása minden kártyán
if ($IPV6_KI) { Get-NetAdapter | ForEach-Object { Disable-NetAdapterBinding -Name $_.Name -ComponentID ms_tcpip6 } }
# [-] Ellenőrzés, utána gépnév és újraindítás
'== ELLENORZES =='
Start-Sleep 5
Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -ne '127.0.0.1' | Format-Table InterfaceAlias, IPAddress, PrefixLength, PrefixOrigin -AutoSize
Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Format-Table InterfaceAlias, NextHop -AutoSize
Get-DnsClientServerAddress -AddressFamily IPv4 | Where-Object ServerAddresses | Format-Table InterfaceAlias, ServerAddresses -AutoSize
(Get-TimeZone).Id
if ($env:COMPUTERNAME -ne $NEV) { Rename-Computer -NewName $NEV -Force -WarningAction SilentlyContinue }
"Ujraindul 15 masodperc mulva. Utana: hostname -> $NEV"
Start-Sleep 15
Restart-Computer -Force
'@
$SZKRIPT['s04_lemez_a'] = @'
# 04_lemez.ps1 - SZERVER: új lemez, partíciók, NTFS, meghajtóbetű. Újra is futtatható: a kész partícióhoz nem nyúl.
# ===== VÁLTOZÓK =====
$LEMEZ=20                             # melyik lemez: a mérete GB-ban (Get-Disk mutatja)
# soronként egy partíció - méret GB:címke:meghajtóbetű   ('max' = a teljes maradék hely)
$PARTICIOK='5:Adat:F'
#$MBR='igen'                          # ha MBR partíciós tábla kell (különben GPT)
#$LOGIKAI='3:Data3:H
#2:Data2:I'                           # ha logikai partíciók is kellenek (MBR is kell hozzá, és a PARTICIOK-ban ne legyen max)
#$KITERJESZTETT_GB=9                  # ha meg van adva a kiterjesztett partíció mérete (különben a teljes maradék)
# ===== PARANCSOK - nem kell átírni =====
# [LEMEZ] A lemez megkeresése (az üreset választja), bekapcsolása
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
$D = Get-Disk | Where-Object Size -eq ($LEMEZ * 1GB) | Sort-Object { $_.PartitionStyle -ne 'RAW' }, Number | Select-Object -First 1
if (-not $D) { "HIBA: nincs $LEMEZ GB-os lemez. Ami van:"; Get-Disk | Format-Table Number, @{n='GB'; e={$_.Size / 1GB}}, PartitionStyle, OperationalStatus -AutoSize; exit }
if ($D.IsOffline) { Set-Disk -Number $D.Number -IsOffline $false }
if ($D.IsReadOnly) { Set-Disk -Number $D.Number -IsReadOnly $false }
# [MBR] Partíciós tábla: GPT vagy MBR
$TABLA = 'GPT'
if ($MBR) { $TABLA = 'MBR' }
if ($D.PartitionStyle -eq 'RAW') { Initialize-Disk -Number $D.Number -PartitionStyle $TABLA }
# [PARTICIOK] Partíciók
function particio($Sor) {
    $m, $c, $b = $Sor -split ':'
    if (Get-Volume -DriveLetter $b -ErrorAction SilentlyContinue) { "${b}: mar letezik, nem nyulok hozza"; return }
    $x = @{ Size = [int]("0$m" -replace 'max') * 1GB }
    if ($m -eq 'max') { $x = @{ UseMaximumSize = $true } }
    New-Partition -DiskNumber $D.Number -DriveLetter $b @x | Format-Volume -FileSystem NTFS -NewFileSystemLabel $c -Confirm:$false | Out-Null
}
foreach ($s in sorok $PARTICIOK) { particio $s }
# [LOGIKAI KITERJESZTETT_GB] Kiterjesztett partíció, benne a logikaiak
if ($LOGIKAI) {
    if (-not (Get-Partition -DiskNumber $D.Number -ErrorAction SilentlyContinue | Where-Object Type -like '*Extended*')) {
        $x = @{ UseMaximumSize = $true }
        if ($KITERJESZTETT_GB) { $x = @{ Size = $KITERJESZTETT_GB * 1GB } }
        New-Partition -DiskNumber $D.Number -MbrType Extended @x | Out-Null
    }
    foreach ($s in sorok $LOGIKAI) { particio $s }
}
# [-] Ellenőrzés
'== ELLENORZES =='
Get-Partition -DiskNumber $D.Number | Format-Table PartitionNumber, DriveLetter, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}}, Type -AutoSize
Get-Volume | Where-Object DriveLetter | Sort-Object DriveLetter | Format-Table DriveLetter, FileSystemLabel, FileSystem, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
'@
$SZKRIPT['s04_lemez_b'] = @'
# 04_lemez.ps1 - SZERVER: új lemez, partíciók, NTFS, meghajtóbetű. Újra is futtatható: a kész partícióhoz nem nyúl.
# ===== VÁLTOZÓK =====
$LEMEZ=30                             # melyik lemez: a mérete GB-ban (Get-Disk mutatja)
# soronként egy partíció - méret GB:címke:meghajtóbetű   ('max' = a teljes maradék hely)
$PARTICIOK='max:Mentes:G'
#$MBR='igen'                          # ha MBR partíciós tábla kell (különben GPT)
#$LOGIKAI='3:Data3:H
#2:Data2:I'                           # ha logikai partíciók is kellenek (MBR is kell hozzá, és a PARTICIOK-ban ne legyen max)
#$KITERJESZTETT_GB=9                  # ha meg van adva a kiterjesztett partíció mérete (különben a teljes maradék)
# ===== PARANCSOK - nem kell átírni =====
# [LEMEZ] A lemez megkeresése (az üreset választja), bekapcsolása
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
$D = Get-Disk | Where-Object Size -eq ($LEMEZ * 1GB) | Sort-Object { $_.PartitionStyle -ne 'RAW' }, Number | Select-Object -First 1
if (-not $D) { "HIBA: nincs $LEMEZ GB-os lemez. Ami van:"; Get-Disk | Format-Table Number, @{n='GB'; e={$_.Size / 1GB}}, PartitionStyle, OperationalStatus -AutoSize; exit }
if ($D.IsOffline) { Set-Disk -Number $D.Number -IsOffline $false }
if ($D.IsReadOnly) { Set-Disk -Number $D.Number -IsReadOnly $false }
# [MBR] Partíciós tábla: GPT vagy MBR
$TABLA = 'GPT'
if ($MBR) { $TABLA = 'MBR' }
if ($D.PartitionStyle -eq 'RAW') { Initialize-Disk -Number $D.Number -PartitionStyle $TABLA }
# [PARTICIOK] Partíciók
function particio($Sor) {
    $m, $c, $b = $Sor -split ':'
    if (Get-Volume -DriveLetter $b -ErrorAction SilentlyContinue) { "${b}: mar letezik, nem nyulok hozza"; return }
    $x = @{ Size = [int]("0$m" -replace 'max') * 1GB }
    if ($m -eq 'max') { $x = @{ UseMaximumSize = $true } }
    New-Partition -DiskNumber $D.Number -DriveLetter $b @x | Format-Volume -FileSystem NTFS -NewFileSystemLabel $c -Confirm:$false | Out-Null
}
foreach ($s in sorok $PARTICIOK) { particio $s }
# [LOGIKAI KITERJESZTETT_GB] Kiterjesztett partíció, benne a logikaiak
if ($LOGIKAI) {
    if (-not (Get-Partition -DiskNumber $D.Number -ErrorAction SilentlyContinue | Where-Object Type -like '*Extended*')) {
        $x = @{ UseMaximumSize = $true }
        if ($KITERJESZTETT_GB) { $x = @{ Size = $KITERJESZTETT_GB * 1GB } }
        New-Partition -DiskNumber $D.Number -MbrType Extended @x | Out-Null
    }
    foreach ($s in sorok $LOGIKAI) { particio $s }
}
# [-] Ellenőrzés
'== ELLENORZES =='
Get-Partition -DiskNumber $D.Number | Format-Table PartitionNumber, DriveLetter, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}}, Type -AutoSize
Get-Volume | Where-Object DriveLetter | Sort-Object DriveLetter | Format-Table DriveLetter, FileSystemLabel, FileSystem, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
'@
$SZKRIPT['s04_lemez_mbr'] = @'
# 04_lemez.ps1 - SZERVER: új lemez, partíciók, NTFS, meghajtóbetű. Újra is futtatható: a kész partícióhoz nem nyúl.
# ===== VÁLTOZÓK =====
$LEMEZ=12                             # melyik lemez: a mérete GB-ban (Get-Disk mutatja)
# soronként egy partíció - méret GB:címke:meghajtóbetű   ('max' = a teljes maradék hely)
$PARTICIOK='2:Data1:L'
$MBR='igen'                          # ha MBR partíciós tábla kell (különben GPT)
$LOGIKAI='3:Data3:M
2:Data2:N'                           # ha logikai partíciók is kellenek (MBR is kell hozzá, és a PARTICIOK-ban ne legyen max)
$KITERJESZTETT_GB=9                  # ha meg van adva a kiterjesztett partíció mérete (különben a teljes maradék)
# ===== PARANCSOK - nem kell átírni =====
# [LEMEZ] A lemez megkeresése (az üreset választja), bekapcsolása
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
$D = Get-Disk | Where-Object Size -eq ($LEMEZ * 1GB) | Sort-Object { $_.PartitionStyle -ne 'RAW' }, Number | Select-Object -First 1
if (-not $D) { "HIBA: nincs $LEMEZ GB-os lemez. Ami van:"; Get-Disk | Format-Table Number, @{n='GB'; e={$_.Size / 1GB}}, PartitionStyle, OperationalStatus -AutoSize; exit }
if ($D.IsOffline) { Set-Disk -Number $D.Number -IsOffline $false }
if ($D.IsReadOnly) { Set-Disk -Number $D.Number -IsReadOnly $false }
# [MBR] Partíciós tábla: GPT vagy MBR
$TABLA = 'GPT'
if ($MBR) { $TABLA = 'MBR' }
if ($D.PartitionStyle -eq 'RAW') { Initialize-Disk -Number $D.Number -PartitionStyle $TABLA }
# [PARTICIOK] Partíciók
function particio($Sor) {
    $m, $c, $b = $Sor -split ':'
    if (Get-Volume -DriveLetter $b -ErrorAction SilentlyContinue) { "${b}: mar letezik, nem nyulok hozza"; return }
    $x = @{ Size = [int]("0$m" -replace 'max') * 1GB }
    if ($m -eq 'max') { $x = @{ UseMaximumSize = $true } }
    New-Partition -DiskNumber $D.Number -DriveLetter $b @x | Format-Volume -FileSystem NTFS -NewFileSystemLabel $c -Confirm:$false | Out-Null
}
foreach ($s in sorok $PARTICIOK) { particio $s }
# [LOGIKAI KITERJESZTETT_GB] Kiterjesztett partíció, benne a logikaiak
if ($LOGIKAI) {
    if (-not (Get-Partition -DiskNumber $D.Number -ErrorAction SilentlyContinue | Where-Object Type -like '*Extended*')) {
        $x = @{ UseMaximumSize = $true }
        if ($KITERJESZTETT_GB) { $x = @{ Size = $KITERJESZTETT_GB * 1GB } }
        New-Partition -DiskNumber $D.Number -MbrType Extended @x | Out-Null
    }
    foreach ($s in sorok $LOGIKAI) { particio $s }
}
# [-] Ellenőrzés
'== ELLENORZES =='
Get-Partition -DiskNumber $D.Number | Format-Table PartitionNumber, DriveLetter, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}}, Type -AutoSize
Get-Volume | Where-Object DriveLetter | Sort-Object DriveLetter | Format-Table DriveLetter, FileSystemLabel, FileSystem, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
'@
$SZKRIPT['s05_raid5'] = @'
# 05_raid.ps1 - SZERVER: RAID tárolóhelyekkel (Storage Spaces). Lemezenként legalább 4 GB kell.
# ===== VÁLTOZÓK =====
$SZINT=5                              # 0 = csíkozás · 1 = tükör (2 lemeztől) · 5 = paritás (3 lemeztől) · 10 = csíkozott tükör (4 lemeztől)
$LEMEZEK=10                           # a lemezek mérete GB-ban: az összes ilyen méretű szabad lemezt felhasználja
$CIMKE='RAID5'                        # a kötet neve és címkéje
$BETU='R'                             # meghajtóbetű
#$TORLES='igen'                       # ha előbb a régi RAID-et törölni kell (gyakorláskor, az új szint előtt) - az adatai elvesznek!
$TARTALEK=1                          # ha ennyi lemez tartalék (hot spare) legyen
# ===== PARANCSOK - nem kell átírni =====
# [TORLES] A régi tömb törlése, a lemezek újra szabadok
if ($TORLES) {
    Get-VirtualDisk -ErrorAction SilentlyContinue | Remove-VirtualDisk -Confirm:$false
    Get-StoragePool -IsPrimordial $false -ErrorAction SilentlyContinue | Remove-StoragePool -Confirm:$false
    Get-PhysicalDisk | Where-Object Size -eq ($LEMEZEK * 1GB) | Reset-PhysicalDisk
}
# [SZINT LEMEZEK] A szabad lemezek és a szint
$PD = @(Get-PhysicalDisk -CanPool $true | Where-Object { [math]::Round($_.Size / 1GB) -eq $LEMEZEK })
"Szabad lemez: $($PD.Count) db"
if ($PD.Count -lt 2) { 'HIBA: nincs eleg szabad lemez'; Get-PhysicalDisk | Format-Table FriendlyName, CanPool, CannotPoolReason, @{n='GB'; e={$_.Size / 1GB}} -AutoSize; exit }
$TIPUS = @{ 0 = 'Simple'; 1 = 'Mirror'; 5 = 'Parity'; 10 = 'Mirror' }[[int]$SZINT]
New-StoragePool -FriendlyName 'RAIDPool' -StorageSubsystemFriendlyName 'Windows Storage*' -PhysicalDisks $PD | Out-Null
# [TARTALEK] Tartalék lemez
if ($TARTALEK) { $PD | Select-Object -Last $TARTALEK | Set-PhysicalDisk -Usage HotSpare }
# [CIMKE BETU] Virtuális lemez, partíció, formázás
$x = @{}
if ([int]$SZINT -eq 10) { $x.NumberOfColumns = 2 }
New-VirtualDisk -StoragePoolFriendlyName 'RAIDPool' -FriendlyName $CIMKE -ResiliencySettingName $TIPUS -UseMaximumSize -ProvisioningType Fixed @x | Out-Null
Get-VirtualDisk -FriendlyName $CIMKE | Get-Disk | Initialize-Disk -PartitionStyle GPT -PassThru |
    New-Partition -DriveLetter $BETU -UseMaximumSize | Format-Volume -FileSystem NTFS -NewFileSystemLabel $CIMKE -Confirm:$false | Out-Null
# [-] Ellenőrzés
'== ELLENORZES =='
Get-VirtualDisk | Format-Table FriendlyName, ResiliencySettingName, OperationalStatus, HealthStatus, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
Get-StoragePool -IsPrimordial $false | Get-PhysicalDisk | Format-Table FriendlyName, Usage, OperationalStatus, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
Get-Volume -DriveLetter $BETU | Format-Table DriveLetter, FileSystemLabel, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
'@
$SZKRIPT['s05_raid10'] = @'
# 05_raid.ps1 - SZERVER: RAID tárolóhelyekkel (Storage Spaces). Lemezenként legalább 4 GB kell.
# ===== VÁLTOZÓK =====
$SZINT=10                              # 0 = csíkozás · 1 = tükör (2 lemeztől) · 5 = paritás (3 lemeztől) · 10 = csíkozott tükör (4 lemeztől)
$LEMEZEK=10                           # a lemezek mérete GB-ban: az összes ilyen méretű szabad lemezt felhasználja
$CIMKE='RAID10'                        # a kötet neve és címkéje
$BETU='R'                             # meghajtóbetű
$TORLES='igen'                       # ha előbb a régi RAID-et törölni kell (gyakorláskor, az új szint előtt) - az adatai elvesznek!
#$TARTALEK=1                          # ha ennyi lemez tartalék (hot spare) legyen
# ===== PARANCSOK - nem kell átírni =====
# [TORLES] A régi tömb törlése, a lemezek újra szabadok
if ($TORLES) {
    Get-VirtualDisk -ErrorAction SilentlyContinue | Remove-VirtualDisk -Confirm:$false
    Get-StoragePool -IsPrimordial $false -ErrorAction SilentlyContinue | Remove-StoragePool -Confirm:$false
    Get-PhysicalDisk | Where-Object Size -eq ($LEMEZEK * 1GB) | Reset-PhysicalDisk
}
# [SZINT LEMEZEK] A szabad lemezek és a szint
$PD = @(Get-PhysicalDisk -CanPool $true | Where-Object { [math]::Round($_.Size / 1GB) -eq $LEMEZEK })
"Szabad lemez: $($PD.Count) db"
if ($PD.Count -lt 2) { 'HIBA: nincs eleg szabad lemez'; Get-PhysicalDisk | Format-Table FriendlyName, CanPool, CannotPoolReason, @{n='GB'; e={$_.Size / 1GB}} -AutoSize; exit }
$TIPUS = @{ 0 = 'Simple'; 1 = 'Mirror'; 5 = 'Parity'; 10 = 'Mirror' }[[int]$SZINT]
New-StoragePool -FriendlyName 'RAIDPool' -StorageSubsystemFriendlyName 'Windows Storage*' -PhysicalDisks $PD | Out-Null
# [TARTALEK] Tartalék lemez
if ($TARTALEK) { $PD | Select-Object -Last $TARTALEK | Set-PhysicalDisk -Usage HotSpare }
# [CIMKE BETU] Virtuális lemez, partíció, formázás
$x = @{}
if ([int]$SZINT -eq 10) { $x.NumberOfColumns = 2 }
New-VirtualDisk -StoragePoolFriendlyName 'RAIDPool' -FriendlyName $CIMKE -ResiliencySettingName $TIPUS -UseMaximumSize -ProvisioningType Fixed @x | Out-Null
Get-VirtualDisk -FriendlyName $CIMKE | Get-Disk | Initialize-Disk -PartitionStyle GPT -PassThru |
    New-Partition -DriveLetter $BETU -UseMaximumSize | Format-Volume -FileSystem NTFS -NewFileSystemLabel $CIMKE -Confirm:$false | Out-Null
# [-] Ellenőrzés
'== ELLENORZES =='
Get-VirtualDisk | Format-Table FriendlyName, ResiliencySettingName, OperationalStatus, HealthStatus, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
Get-StoragePool -IsPrimordial $false | Get-PhysicalDisk | Format-Table FriendlyName, Usage, OperationalStatus, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
Get-Volume -DriveLetter $BETU | Format-Table DriveLetter, FileSystemLabel, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
'@
$SZKRIPT['s06_csikozott_bovit'] = @'
# 06_kotet.ps1 - SZERVER: kis lemezek (4 GB alatt) összefogása egy kötetbe (diskpart, dinamikus lemez) · meglévő kötet bővítése
# ===== VÁLTOZÓK =====
$LEMEZEK=1                            # a két lemez mérete GB-ban · ha csak bővíteni kell: 0
$CIMKE='WEB'
$BETU='W'
$MOD='stripe'                         # stripe = csíkozott (RAID 0) · mirror = tükrözött (RAID 1)
$BOVITES='F:max'                     # ha egy meglévő kötetet növelni kell - betű:új méret GB-ban, vagy betű:max
# ===== PARANCSOK - nem kell átírni =====
# [LEMEZEK CIMKE BETU MOD] A két lemez bekapcsolása, dinamikussá alakítása, közös kötet
if ($LEMEZEK) {
    $L = @(Get-Disk | Where-Object Size -eq ($LEMEZEK * 1GB))
    if ($L.Count -lt 2) { "HIBA: nincs ket $LEMEZEK GB-os lemez"; Get-Disk | Format-Table Number, @{n='GB'; e={$_.Size / 1GB}} -AutoSize; exit }
    $L | Set-Disk -IsOffline $false
    $L | Set-Disk -IsReadOnly $false
    $L | Where-Object PartitionStyle -eq 'RAW' | Initialize-Disk -PartitionStyle MBR
    $a, $b = $L[0].Number, $L[1].Number
    "select disk $a", 'convert dynamic', "select disk $b", 'convert dynamic', "create volume $MOD disk=$a,$b", "format fs=ntfs quick label=$CIMKE", "assign letter=$BETU" | diskpart
}
# [BOVITES] Meglévő kötet bővítése a mögötte lévő szabad helyre
if ($BOVITES) {
    $b, $m = $BOVITES -split ':'
    $uj = if ($m -eq 'max') { (Get-PartitionSupportedSize -DriveLetter $b).SizeMax } else { [int]$m * 1GB }
    Resize-Partition -DriveLetter $b -Size $uj
}
# [-] Ellenőrzés
'== ELLENORZES =='
Get-Volume | Where-Object DriveLetter | Sort-Object DriveLetter | Format-Table DriveLetter, FileSystemLabel, FileSystem, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
'@
$SZKRIPT['s06_tukrozott'] = @'
# 06_kotet.ps1 - SZERVER: kis lemezek (4 GB alatt) összefogása egy kötetbe (diskpart, dinamikus lemez) · meglévő kötet bővítése
# ===== VÁLTOZÓK =====
$LEMEZEK=2                            # a két lemez mérete GB-ban · ha csak bővíteni kell: 0
$CIMKE='TUKOR'
$BETU='T'
$MOD='mirror'                         # stripe = csíkozott (RAID 0) · mirror = tükrözött (RAID 1)
#$BOVITES='F:max'                     # ha egy meglévő kötetet növelni kell - betű:új méret GB-ban, vagy betű:max
# ===== PARANCSOK - nem kell átírni =====
# [LEMEZEK CIMKE BETU MOD] A két lemez bekapcsolása, dinamikussá alakítása, közös kötet
if ($LEMEZEK) {
    $L = @(Get-Disk | Where-Object Size -eq ($LEMEZEK * 1GB))
    if ($L.Count -lt 2) { "HIBA: nincs ket $LEMEZEK GB-os lemez"; Get-Disk | Format-Table Number, @{n='GB'; e={$_.Size / 1GB}} -AutoSize; exit }
    $L | Set-Disk -IsOffline $false
    $L | Set-Disk -IsReadOnly $false
    $L | Where-Object PartitionStyle -eq 'RAW' | Initialize-Disk -PartitionStyle MBR
    $a, $b = $L[0].Number, $L[1].Number
    "select disk $a", 'convert dynamic', "select disk $b", 'convert dynamic', "create volume $MOD disk=$a,$b", "format fs=ntfs quick label=$CIMKE", "assign letter=$BETU" | diskpart
}
# [BOVITES] Meglévő kötet bővítése a mögötte lévő szabad helyre
if ($BOVITES) {
    $b, $m = $BOVITES -split ':'
    $uj = if ($m -eq 'max') { (Get-PartitionSupportedSize -DriveLetter $b).SizeMax } else { [int]$m * 1GB }
    Resize-Partition -DriveLetter $b -Size $uj
}
# [-] Ellenőrzés
'== ELLENORZES =='
Get-Volume | Where-Object DriveLetter | Sort-Object DriveLetter | Format-Table DriveLetter, FileSystemLabel, FileSystem, @{n='GB'; e={[math]::Round($_.Size / 1GB, 2)}} -AutoSize
'@
$SZKRIPT['s02b_helyi'] = @'
# 02b_helyi.ps1 - NINCS TARTOMÁNY (munkacsoport): helyi csoportok és felhasználók. Újra is futtatható.
# ===== VÁLTOZÓK =====
# soronként egy csoport:  csoport: a tagjai szóközzel (egy ember több csoportban is lehet; tag nélkül is jó)
$CSOPORTOK='Gazdasagi: gazd1 gazd2
IT: it1
Ures:'
$JELSZO='Password123'                 # mindenki jelszava
# "KINEK" alább: felhasználók szóközzel, vagy: mindenki
$TELJES_NEVEK='gazd1:Kiss Anna
it1:Nagy Béla'                       # ha teljes név is kell - soronként felhasználó:teljes név
$RENDSZERGAZDA='it1'                 # ha helyi rendszergazda is legyen - KINEK
$TAVOLI_ASZTAL='it1'                 # ha távoli asztalon is beléphessen - KINEK
$JELSZO_FIX='gazd1'               # ha a jelszavát NEM változtathatja meg - KINEK
$LETILTVA='gazd2'                    # ha a fiók legyen letiltva - KINEK
# ===== PARANCSOK - nem kell átírni =====
# [-] Segédek
$JEL = ConvertTo-SecureString $JELSZO -AsPlainText -Force
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
function tag($Csoport, $Login) { if (-not (Get-LocalGroupMember -Group $Csoport -Member $Login -ErrorAction SilentlyContinue)) { Add-LocalGroupMember -Group $Csoport -Member $Login } }
$MIND = @(foreach ($s in sorok $CSOPORTOK) { -split ($s -split ':', 2)[1] }) | Sort-Object -Unique
function kik($K) { foreach ($n in szavak $K) { if ($n -eq 'mindenki') { $MIND } else { $n } } }
# [CSOPORTOK JELSZO] Csoportok és tagjaik
foreach ($s in sorok $CSOPORTOK) {
    $cs, $t = $s -split ':', 2
    if (-not (Get-LocalGroup -Name $cs -ErrorAction SilentlyContinue)) { New-LocalGroup -Name $cs | Out-Null }
    foreach ($l in szavak $t) {
        if (-not (Get-LocalUser -Name $l -ErrorAction SilentlyContinue)) { New-LocalUser -Name $l -Password $JEL -PasswordNeverExpires -AccountNeverExpires | Out-Null }
        tag 'Users' $l; tag $cs $l
    }
}
# [TELJES_NEVEK] Teljes nevek
foreach ($s in sorok $TELJES_NEVEK) { $l, $t = $s -split ':', 2; Set-LocalUser -Name $l -FullName $t }
# [RENDSZERGAZDA] Helyi rendszergazda
foreach ($l in kik $RENDSZERGAZDA) { tag 'Administrators' $l }
# [TAVOLI_ASZTAL] Távoli asztal
foreach ($l in kik $TAVOLI_ASZTAL) { tag 'Remote Desktop Users' $l }
# [JELSZO_FIX] A jelszavát nem változtathatja meg
foreach ($l in kik $JELSZO_FIX) { Set-LocalUser -Name $l -UserMayChangePassword $false }
# [LETILTVA] Letiltott fiók
foreach ($l in kik $LETILTVA) { Disable-LocalUser -Name $l }
# [-] Ellenőrzés
'== ELLENORZES =='
Get-LocalUser | Where-Object Name -in $MIND | Format-Table Name, FullName, Enabled, UserMayChangePassword, PasswordExpires -AutoSize
foreach ($s in sorok $CSOPORTOK) { $cs = ($s -split ':')[0]; "$cs -> " + (@(Get-LocalGroupMember -Group $cs | ForEach-Object Name) -join ' ') }
'@
$SZKRIPT['s14_tavoli_mcs'] = @'
# 14_tavoli_eleres.ps1 - SZERVER (vagy KLIENS): távoli asztal (RDP), PowerShell-távelérés (WinRM), SSH. Újra is futtatható.
# ===== VÁLTOZÓK =====
$RDP='igen'                          # ha távoli asztal kell
$RDP_KIK='gazd1'                      # - ha a rendszergazdákon kívül mások is beléphetnek távoli asztalon - csoport vagy felhasználó
$WINRM='igen'                        # ha a szervert távolról PowerShellből kell kezelni (Invoke-Command, Enter-PSSession)
#$SSH='igen'                          # ha SSH-n is el kell érni a gépet
#$CSAK_INNEN='192.168.50.0/24'        # ha a távoli elérés csak erről a hálóról engedélyezett
# ===== PARANCSOK - nem kell átírni =====
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
# [RDP RDP_KIK] Távoli asztal: bekapcsolás, tűzfal, jogosultak
if ($RDP) {
    Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
    Enable-NetFirewallRule -DisplayGroup 'Remote Desktop'
    if ($RDP_KIK) {
        $dc = (Get-CimInstance Win32_ComputerSystem).DomainRole -ge 4
        foreach ($k in szavak $RDP_KIK) { if ($dc) { Add-ADGroupMember -Identity 'Remote Desktop Users' -Members $k } else { Add-LocalGroupMember -Group 'Remote Desktop Users' -Member $k -ErrorAction SilentlyContinue } }
    }
}
# [WINRM] PowerShell-távelérés
if ($WINRM) { Enable-PSRemoting -Force -SkipNetworkProfileCheck | Out-Null; Enable-NetFirewallRule -DisplayGroup 'Windows Remote Management' }
# [SSH] OpenSSH-kiszolgáló
if ($SSH) {
    if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) { Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0 | Out-Null }
    Set-Service sshd -StartupType Automatic; Start-Service sshd
    if (-not (Get-NetFirewallRule -DisplayName 'SSH 22' -ErrorAction SilentlyContinue)) { New-NetFirewallRule -DisplayName 'SSH 22' -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow | Out-Null }
}
# [CSAK_INNEN] Csak a megadott hálóról
if ($CSAK_INNEN) {
    if ($RDP) { Set-NetFirewallRule -DisplayGroup 'Remote Desktop' -RemoteAddress $CSAK_INNEN }
    if ($WINRM) { Set-NetFirewallRule -DisplayGroup 'Windows Remote Management' -RemoteAddress $CSAK_INNEN }
    if ($SSH) { Set-NetFirewallRule -DisplayName 'SSH 22' -RemoteAddress $CSAK_INNEN; Get-NetFirewallRule -Name 'OpenSSH-Server*' -ErrorAction SilentlyContinue | Set-NetFirewallRule -RemoteAddress $CSAK_INNEN }
}
# [-] Ellenőrzés: ezeken a portokon figyel (3389 = RDP · 5985 = WinRM · 22 = SSH)
'== ELLENORZES =='
Get-NetTCPConnection -State Listen -LocalPort 3389, 5985, 22 -ErrorAction SilentlyContinue | Sort-Object LocalPort -Unique | Format-Table LocalPort, State -AutoSize
Get-Service TermService, WinRM, sshd -ErrorAction SilentlyContinue | Format-Table Name, Status, StartType -AutoSize
'@
$SZKRIPT['s07_mappak_mcs'] = @'
# 07_mappak.ps1 - SZERVER: mappák, NTFS-jogok, megosztás, kvóta, fájlszűrés, meghajtók. Újra is futtatható.
# ===== VÁLTOZÓK =====
# soronként egy mappa:  mappa | KI:jog KI:jog | megosztás neve
#   KI = csoport, felhasználó vagy mindenki · jog: M = írhatja, RX = csak olvassa, F = teljes · akit nem írsz oda, az nem fér hozzá
#   megosztás neve: - = nincs megosztva · ha $ a vége (Penzugy$), akkor rejtett
$MAPPAK='F:\Munka\Gazdasagi | Gazdasagi:M | Gazdasagi
F:\Munka\IT | IT:M | IT$
F:\Munka\Kozos | mindenki:RX IT:M | Kozos'
$MEGOSZTASI_JOG='Everyone:Full'       # KI:Full, KI:Change vagy KI:Read (a tényleges jogot az NTFS adja)
#$ACL_MOD='igen'                      # ha a feladat kifejezetten Get-Acl / Set-Acl használatát kéri (icacls helyett)
$TESZTFAJL=2                        # ha ennyi tesztfájl kell minden mappába
#$CSAK_LATHATO='Kozos'                # ha a megosztásban mindenki csak azt lássa, amihez joga van - megosztás neve
#$TILTOTT_FAJLOK='Kozos:mp3 mp4 exe'  # ha bizonyos fájltípusok tiltva vannak - megosztás neve:kiterjesztések
#$KVOTA_MAPPA='C:\Ceg\Penzugy:500'    # ha EGY MAPPA mérete korlátozott - mappa:MB
#$PUHA_KVOTA='C:\Ceg\HR:300'          # ha a korlát csak figyelmeztessen, ne tiltson - mappa:MB
$KVOTA_FELH='F:gazd1 it1:7:10'     # ha FELHASZNÁLÓNKÉNT van korlát egy meghajtón - betű:KIK:figyelmeztetés MB:korlát MB
#$HOME_MAPPA='E:\Homes | H | mindenki'  # ha mindenkinek saját (home) mappa kell meghajtóként - hová | betű | KINEK
#$HOME_KVOTA=100                      # ha minden home mappa legfeljebb ennyi MB lehet (a később létrejövők is)
#$MEGHAJTO='K:Kozos'                  # ha egy megosztás belépéskor mindenkinél meghajtóként jelenjen meg - betű:megosztás neve
#$MEGHAJTO_CIMKE='Közös'              # - ha a meghajtónak saját neve is legyen a Fájlkezelőben
#$VANDORPROFIL='C:\Profilok'          # ha a felhasználók profilja a szerveren legyen (roaming) - mappa
#$ARNYEK='E'                          # ha árnyékmásolat (korábbi verziók) kell egy meghajtóra - betű
$JOGPROBA='gazd1:Password123 it1:Password123'       # ha a jogokat a felhasználók nevében kell kipróbálni, belépés nélkül - felhasználó:jelszó (több is szóközzel)
# ===== PARANCSOK - nem kell átírni =====
# [-] Segédek
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
$TARTOMANYI = (Get-CimInstance Win32_ComputerSystem).PartOfDomain
$MINDENKI = if ($TARTOMANYI) { 'Domain Users' } else { 'Users' }
$ALAP = 'Administrators:(OI)(CI)F', 'SYSTEM:(OI)(CI)F'        # ők mindig teljes joggal
function kik($K) {                                 # felhasználó, csoport vagy mindenki -> bejelentkezési nevek
    foreach ($n in szavak $K) {
        if (-not $TARTOMANYI) { $n }
        elseif ($n -eq 'mindenki') { Get-ADUser -Filter * | ForEach-Object SamAccountName | Where-Object { $_ -notin 'Administrator', 'Guest', 'krbtgt' } }
        elseif (Get-ADGroup -Filter "Name -eq '$n'") { Get-ADGroupMember -Identity $n -Recursive | ForEach-Object SamAccountName }
        else { $n }
    }
}
function megoszt($Nev, $Ut, $Jog) {                # megosztás (ha már van ilyen nevű, lecseréli)
    if (Get-SmbShare -Name $Nev -ErrorAction SilentlyContinue) { Remove-SmbShare -Name $Nev -Force }
    $k, $j = $Jog -split ':'; $x = @{ "${j}Access" = $k }
    New-SmbShare -Name $Nev -Path $Ut @x | Out-Null
}
function fsrm { if (-not (Get-WindowsFeature FS-Resource-Manager).Installed) { Install-WindowsFeature -Name FS-Resource-Manager -IncludeManagementTools | Out-Null } }
function szet($s) { $i = $s.LastIndexOf(':'); $s.Substring(0, $i).Trim(); $s.Substring($i + 1).Trim() }     # 'C:\Mappa:500' -> mappa, szám
if (-not $TARTOMANYI) { Set-NetConnectionProfile -NetworkCategory Private; Enable-NetFirewallRule -DisplayGroup 'File and Printer Sharing' }
# [MAPPAK MEGOSZTASI_JOG] Mappák, jogok (öröklődés ki, a fájlok és almappák öröklik), megosztás
foreach ($s in sorok $MAPPAK) {
    $ut, $jogok, $nev = $s -split '\|' | ForEach-Object { $_.Trim() }
    New-Item -ItemType Directory -Path $ut -Force | Out-Null
    $PAR = @(foreach ($j in szavak $jogok) { $k, $jog = $j -split ':'; if ($k -eq 'mindenki') { $k = $MINDENKI }; , @($k, $jog) })
    # [ACL_MOD]
    if ($ACL_MOD) {
        $acl = Get-Acl $ut; $acl.SetAccessRuleProtection($true, $true); Set-Acl -Path $ut -AclObject $acl      # öröklődés ki, a meglévő jogok maradnak
        $acl = Get-Acl $ut; $acl.PurgeAccessRules([System.Security.Principal.NTAccount]'BUILTIN\Users')        # a Users ki
        foreach ($p in $PAR) {
            $r = @{ F = 'FullControl'; M = 'Modify'; RX = 'ReadAndExecute' }[$p[1]]
            $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($p[0], $r, 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
        }
        Set-Acl -Path $ut -AclObject $acl
    }
    if (-not $ACL_MOD) { icacls $ut /inheritance:r /grant:r $ALAP @($PAR | ForEach-Object { "$($_[0]):(OI)(CI)$($_[1])" }) | Out-Null }
    if ($nev -and $nev -ne '-') { megoszt $nev $ut $MEGOSZTASI_JOG }
    # [TESZTFAJL]
    if ($TESZTFAJL) { foreach ($i in 1..$TESZTFAJL) { Get-Date | Out-File "$ut\adat_$i.txt" } }
}
# [CSAK_LATHATO] Hozzáférés-alapú listázás
foreach ($n in szavak $CSAK_LATHATO) { Set-SmbShare -Name $n -FolderEnumerationMode AccessBased -Force }
# [TILTOTT_FAJLOK] Fájlszűrés (FSRM)
foreach ($s in sorok $TILTOTT_FAJLOK) {
    fsrm; $n, $t = $s -split ':', 2; $ut = (Get-SmbShare -Name $n.Trim()).Path; $cs = "Tiltott - $n"
    if (Get-FsrmFileScreen -Path $ut -ErrorAction SilentlyContinue) { Remove-FsrmFileScreen -Path $ut -Confirm:$false }
    if (Get-FsrmFileGroup -Name $cs -ErrorAction SilentlyContinue) { Remove-FsrmFileGroup -Name $cs -Confirm:$false }
    New-FsrmFileGroup -Name $cs -IncludePattern @(-split $t | ForEach-Object { "*.$_" }) | Out-Null
    New-FsrmFileScreen -Path $ut -IncludeGroup $cs -Active | Out-Null
}
# [KVOTA_MAPPA] Kemény kvóta egy mappára (FSRM)
foreach ($s in sorok $KVOTA_MAPPA) {
    fsrm; $ut, $mb = szet $s
    if (Get-FsrmQuota -Path $ut -ErrorAction SilentlyContinue) { Remove-FsrmQuota -Path $ut -Confirm:$false }
    New-FsrmQuota -Path $ut -Size ([int]$mb * 1MB) | Out-Null
}
# [PUHA_KVOTA] Puha kvóta: csak figyelmeztet
foreach ($s in sorok $PUHA_KVOTA) {
    fsrm; $ut, $mb = szet $s
    if (Get-FsrmQuota -Path $ut -ErrorAction SilentlyContinue) { Remove-FsrmQuota -Path $ut -Confirm:$false }
    New-FsrmQuota -Path $ut -Size ([int]$mb * 1MB) -SoftLimit | Out-Null
}
# [KVOTA_FELH] Lemezkvóta felhasználónként (NTFS)
foreach ($s in sorok $KVOTA_FELH) {
    $b, $k, $figy, $max = $s -split ':'
    fsutil quota enforce "${b}:"
    foreach ($l in kik $k) { fsutil quota modify "${b}:" ([int]$figy * 1MB) ([int]$max * 1MB) $l }
    fsutil quota query "${b}:"
}
# [HOME_MAPPA] Saját mappa mindenkinek: csak ő (és a rendszergazda) látja, belépéskor meghajtóként megjelenik
if ($HOME_MAPPA) {
    $hut, $hb, $hk = $HOME_MAPPA -split '\|' | ForEach-Object { $_.Trim() }; $hm = Split-Path $hut -Leaf
    New-Item -ItemType Directory -Path $hut -Force | Out-Null
    icacls $hut /inheritance:r /grant:r $ALAP | Out-Null
    megoszt $hm $hut 'Everyone:Full'
    foreach ($l in kik $hk) {
        New-Item -ItemType Directory -Path "$hut\$l" -Force | Out-Null
        icacls "$hut\$l" /grant:r "${l}:(OI)(CI)F" | Out-Null
        Set-ADUser -Identity $l -HomeDirectory "\\$env:COMPUTERNAME\$hm\$l" -HomeDrive "${hb}:"
    }
}
# [HOME_KVOTA] Automatikus kvóta sablonnal: minden home mappára külön, a később létrejövőkre is
if ($HOME_KVOTA) {
    fsrm; $sb = "Home$HOME_KVOTA"
    if (-not (Get-FsrmQuotaTemplate -Name $sb -ErrorAction SilentlyContinue)) { New-FsrmQuotaTemplate -Name $sb -Size ($HOME_KVOTA * 1MB) | Out-Null }
    if (-not (Get-FsrmAutoQuota -Path $hut -ErrorAction SilentlyContinue)) { New-FsrmAutoQuota -Path $hut -Template $sb | Out-Null }
}
# [MEGHAJTO MEGHAJTO_CIMKE] Meghajtó mindenkinek bejelentkezési szkripttel (NETLOGON\meghajto.cmd)
if ($MEGHAJTO) {
    $b, $m = $MEGHAJTO -split ':'; $cmd = @("net use ${b}: \\$env:COMPUTERNAME\$m /persistent:no")
    if ($MEGHAJTO_CIMKE) { $cmd += "powershell -NoProfile -Command `"[Microsoft.Win32.Registry]::SetValue('HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\MountPoints2\##$env:COMPUTERNAME#$m', '_LabelFromReg', '$MEGHAJTO_CIMKE')`"" }
    Set-Content -Path "$((Get-SmbShare -Name NETLOGON).Path)\meghajto.cmd" -Value $cmd -Encoding Oem
    foreach ($l in kik 'mindenki') { Set-ADUser -Identity $l -ScriptPath 'meghajto.cmd' }
}
# [VANDORPROFIL] Vándorló profil: az első kijelentkezéskor jön létre a mappa
if ($VANDORPROFIL) {
    New-Item -ItemType Directory -Path $VANDORPROFIL -Force | Out-Null
    icacls $VANDORPROFIL /grant 'Domain Users:(OI)(CI)M' | Out-Null
    megoszt 'Profilok' $VANDORPROFIL 'Everyone:Full'
    foreach ($l in kik 'mindenki') { Set-ADUser -Identity $l -ProfilePath "\\$env:COMPUTERNAME\Profilok\$l" }
}
# [ARNYEK] Árnyékmásolat: hely (a meghajtó 10%-a) és egy másolat most
if ($ARNYEK) { vssadmin add shadowstorage "/for=${ARNYEK}:" "/on=${ARNYEK}:" /maxsize=10% | Out-Null; vssadmin create shadow "/for=${ARNYEK}:" }
# [JOGPROBA] A megosztásokat az ő nevükben nyitja meg: olvas és ír (eredmény: C:\jogteszt.csv)
if ($JOGPROBA) {
    $ER = @(); $dom = if ($TARTOMANYI) { $env:USERDOMAIN } else { $env:COMPUTERNAME }
    $CIMEK = @('localhost', $env:COMPUTERNAME, '127.0.0.1') + @((Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -ne '127.0.0.1').IPAddress)      # a szerver nevei: egy néven egyszerre csak egy felhasználó kapcsolódhat
    foreach ($fj in szavak $JOGPROBA) {
        $f, $j = $fj -split ':', 2; $g = ''
        foreach ($c in $CIMEK) {
            $uz = net use "\\$c\IPC$" "/user:$dom\$f" $j 2>&1 | Out-String
            if (-not $LASTEXITCODE) { $g = $c; break }
            if ($uz -notmatch '\b(53|64|67|1219)\b') { break }      # rossz jelszónál nem próbálja tovább, nehogy kizárja a fiókot
        }
        if (-not $g) { "HIBA: $f neveben nem sikerult kapcsolodni: $(($uz -split '\r?\n')[0])"; continue }
        $CIMEK = @($CIMEK | Where-Object { $_ -ne $g }) + $g            # a következő ember másik néven
        foreach ($s in sorok $MAPPAK) {
            $n = ($s -split '\|')[2].Trim(); if (-not $n -or $n -eq '-') { continue }
            $olv = $ir = 'nem'
            try { Get-ChildItem "\\$g\$n" -ErrorAction Stop | Out-Null; $olv = 'igen' } catch { }
            try { 'x' | Out-File "\\$g\$n\jogproba.tmp" -ErrorAction Stop; Remove-Item "\\$g\$n\jogproba.tmp" -Force; $ir = 'igen' } catch { }
            $ER += [pscustomobject]@{ Nev = $f; Megosztas = $n; Olvas = $olv; Ir = $ir }
            net use "\\$g\$n" /delete /y 2>&1 | Out-Null
        }
        net use "\\$g\IPC$" /delete /y 2>&1 | Out-Null
    }
    $ER | Export-Csv C:\jogteszt.csv -Delimiter ';' -NoTypeInformation -Encoding UTF8
}
# [-] Ellenőrzés
'== ELLENORZES =='
foreach ($s in sorok $MAPPAK) { icacls ($s -split '\|')[0].Trim() }
Get-SmbShare | Where-Object Path -notlike 'C:\Windows*' | Where-Object Path | Format-Table Name, Path, FolderEnumerationMode -AutoSize
if ((Get-WindowsFeature FS-Resource-Manager).Installed) {
    Get-FsrmQuota | Format-Table Path, @{n='MB'; e={$_.Size / 1MB}}, SoftLimit -AutoSize
    Get-FsrmAutoQuota | Format-Table Path, Template -AutoSize
    Get-FsrmFileScreen | Format-Table Path, IncludeGroup, Active -AutoSize
}
if ($TARTOMANYI) { Get-ADUser -Filter * -Properties HomeDrive, HomeDirectory, ScriptPath | Where-Object { $_.HomeDrive -or $_.ScriptPath } | Format-Table SamAccountName, HomeDrive, HomeDirectory, ScriptPath -AutoSize }
if ($JOGPROBA) { $ER | Format-Table -AutoSize }
'@
$SZKRIPT['k19_mcs'] = @'
# 19_kliens_meghajtok.ps1 - KLIENS: hálózati meghajtók. A FELHASZNÁLÓKÉNT belépve, SIMA (nem rendszergazdai) PowerShellben futtasd!
# ===== VÁLTOZÓK =====
$SZERVER='192.168.50.1'                    # a szerver neve vagy IP-címe
# soronként egy meghajtó:  betű:megosztás neve
$MEGHAJTOK='X:Gazdasagi
Y:Kozos'
$FELH='CEG-SRV\gazd1'            # ha más nevében kell csatolni (munkacsoport) - SZERVER\felhasználó
$JELSZO='Password123'                # - annak a jelszava
# ===== PARANCSOK - nem kell átírni =====
# [-] Elérhető-e a szerver megosztása (445-ös port)
if (-not (Test-NetConnection $SZERVER -Port 445 -WarningAction SilentlyContinue).TcpTestSucceeded) { "HIBA: a $SZERVER 445-os portja nem erheto el"; exit }
# [FELH JELSZO] Belépési adatok mentése: újraindítás után is kapcsolódik
if ($FELH) { cmdkey "/add:$SZERVER" "/user:$FELH" "/pass:$JELSZO" }
# [SZERVER MEGHAJTOK] Csatolás, újraindítás után is megmarad
foreach ($s in $MEGHAJTOK -split '\r?\n' | Where-Object { $_.Trim() }) {
    $b, $m = $s.Trim() -split ':'
    if (Get-SmbMapping -LocalPath "${b}:" -ErrorAction SilentlyContinue) { Remove-SmbMapping -LocalPath "${b}:" -Force -UpdateProfile }
    New-SmbMapping -LocalPath "${b}:" -RemotePath "\\$SZERVER\$m" -Persistent $true | Out-Null
}
# [-] Ellenőrzés: írható-e
'== ELLENORZES =='
"$(whoami)"
foreach ($d in Get-SmbMapping) {
    $f = "$($d.LocalPath)\proba_$env:USERNAME.txt"
    try { 'x' | Out-File $f -ErrorAction Stop; Remove-Item $f; $j = 'irhato' } catch { $j = 'csak olvashato' }
    "$($d.LocalPath) -> $($d.RemotePath) - $($d.Status) - $j"
}
'@
$SZKRIPT['k21_mcs'] = @'
# 21_kliens_ellenorzes.ps1 - KLIENS: minden próba, OK / HIBA soronként
# ===== VÁLTOZÓK =====
$SZERVER='192.168.50.1'                    # a szerver neve (vagy IP-címe)
# csak azt kapcsold be, ami a feladatban van
#$TARTOMANYBAN='igen'                 # ha a kliens tartománytag
#$INTERNET='igen'                     # ha a kliensnek el kell érnie az internetet (NAT)
#$NEVEK='ceg-srv.ceg.local www.ceg.local'  # ha van DNS - ezeknek a neveknek fel kell oldódniuk
#$WEB='http://intranet.ceg.local http://www.ceg.local:8080'  # ha van web - ezeknek az oldalaknak be kell jönniük
$MEGHAJTOK='X Y'                     # ha a felhasználónál meghajtóknak kell megjelenniük - betűk
$IRHAT='\\192.168.50.1\Gazdasagi'             # ha van megosztás - ezt a bejelentkezett felhasználónak ÍRNIA kell (több is szóközzel)
$CSAK_OLVASHAT='\\192.168.50.1\Kozos'        # - ezt olvasnia kell, írnia NEM szabad
$NEM_LEPHET_BE='\\192.168.50.1\IT$'  # - ezt meg se szabad nyitnia
$PORT_NYITVA='445 3389 5985'         # ha a portokat is meg kell nézni - ezeknek elérhetőnek kell lenniük
$PORT_ZARVA='23'                # - ezeknek nem
# ===== PARANCSOK - nem kell átírni =====
# [-] A próbák kiírása
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
function jo($Ok, $Mit) { if ($Ok) { "OK    $Mit" } else { "HIBA  $Mit" } }
function port($P) { $c = New-Object Net.Sockets.TcpClient; try { $c.ConnectAsync($SZERVER, [int]$P).Wait(3000) -and $c.Connected } catch { $false } finally { $c.Close() } }
function ir($Ut) { try { 'x' | Out-File "$Ut\proba_$env:USERNAME.txt" -ErrorAction Stop; Remove-Item "$Ut\proba_$env:USERNAME.txt"; $true } catch { $false } }
function lat($Ut) { try { Get-ChildItem $Ut -ErrorAction Stop | Out-Null; $true } catch { $false } }
"== ELLENORZES: $env:COMPUTERNAME, $(whoami) -> $SZERVER, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') =="
jo (Test-Connection $SZERVER -Count 1 -Quiet) "ping $SZERVER"
# [TARTOMANYBAN] Él-e a kapcsolat a tartománnyal
if ($TARTOMANYBAN) {
    $cs = Get-CimInstance Win32_ComputerSystem; jo $cs.PartOfDomain "tartomanytag: $($cs.Domain)"
    jo ($env:USERDOMAIN -ne $env:COMPUTERNAME) "tartomanyi felhasznalokent vagy bent: $(whoami)"
    jo (Resolve-DnsName "_ldap._tcp.dc._msdcs.$($cs.Domain)" -Type SRV -ErrorAction SilentlyContinue) 'a kliens megtalalja a tartomanyvezerlot'
}
# [INTERNET] Internet
if ($INTERNET) { jo (Test-Connection 8.8.8.8 -Count 1 -Quiet) 'internet (ping 8.8.8.8)' }
# [NEVEK] DNS-nevek
foreach ($n in szavak $NEVEK) { $c = @(Resolve-DnsName $n -Type A -ErrorAction SilentlyContinue | Where-Object IPAddress)[0].IPAddress; jo $c "DNS: $n -> $c" }
# [WEB] Weboldalak
foreach ($u in szavak $WEB) { $k = try { (Invoke-WebRequest $u -UseBasicParsing -TimeoutSec 8).StatusCode } catch { 0 }; jo ($k -eq 200) "web: $u ($k)" }
# [MEGHAJTOK] Meghajtók
foreach ($b in szavak $MEGHAJTOK) { jo (Test-Path "${b}:\") "meghajto: ${b}: -> $((Get-SmbMapping -LocalPath "${b}:" -ErrorAction SilentlyContinue).RemotePath)" }
# [IRHAT] Írhatja
foreach ($m in szavak $IRHAT) { jo (ir $m) "irhatja: $m" }
# [CSAK_OLVASHAT] Csak olvashatja
foreach ($m in szavak $CSAK_OLVASHAT) { jo ((lat $m) -and -not (ir $m)) "csak olvashatja: $m" }
# [NEM_LEPHET_BE] Nem nyithatja meg
foreach ($m in szavak $NEM_LEPHET_BE) { jo (-not (lat $m)) "nem nyithatja meg: $m" }
# [PORT_NYITVA] Nyitott portok
foreach ($p in szavak $PORT_NYITVA) { jo (port $p) "port nyitva: $p" }
# [PORT_ZARVA] Zárt portok
foreach ($p in szavak $PORT_ZARVA) { jo (-not (port $p)) "port zarva: $p" }
'@
$SZKRIPT['k20_mcs'] = @'
# 20_tavoli.ps1 - KLIENS: parancsok futtatása a szerveren távolról (WinRM). A szerveren előbb: 14. blokk, WINRM.
# ===== VÁLTOZÓK =====
$SZERVER='192.168.50.1'                    # a szerver neve
# mit futtasson a szerveren - soronként egy parancs (amelyik nem kell, töröld ki a sorát)
$PARANCSOK='hostname
Get-LocalGroup Gazdasagi, IT | Format-Table Name -AutoSize'
$FELH='CEG-SRV\Administrator'            # ha más nevében kell csatlakozni (nem a bejelentkezett felhasználóéban)
$JELSZO='Password123'                # - annak a jelszava
$MUNKACSOPORT='igen'                 # ha nincs tartomány: a szerver felvétele a megbízható gépek közé
$KIMENET='C:\mcs_jelentes.txt'   # ha az eredményt fájlba is kell menteni - fájl
# ===== PARANCSOK - nem kell átírni =====
# [MUNKACSOPORT] Megbízható gép (TrustedHosts)
if ($MUNKACSOPORT) { Start-Service WinRM; Set-Item WSMan:\localhost\Client\TrustedHosts -Value $SZERVER -Force }
# [SZERVER] Elérhető-e a WinRM
if (-not (Test-WSMan $SZERVER -ErrorAction SilentlyContinue)) { "HIBA: a $SZERVER WinRM-je nem erheto el (szerveren: 14. blokk, WINRM)"; exit }
$x = @{ ComputerName = $SZERVER }
# [FELH JELSZO] Más felhasználó nevében
if ($FELH) { $x.Credential = New-Object System.Management.Automation.PSCredential($FELH, (ConvertTo-SecureString $JELSZO -AsPlainText -Force)) }
# [PARANCSOK] Futtatás a szerveren
$KI = Invoke-Command @x -ScriptBlock ([scriptblock]::Create("$PARANCSOK")) | Out-String -Width 160
$KI
# [KIMENET] Mentés fájlba
if ($KIMENET) { if (-not (Test-Path (Split-Path $KIMENET))) { New-Item -ItemType Directory -Path (Split-Path $KIMENET) -Force | Out-Null }; $KI | Out-File $KIMENET -Encoding UTF8; Get-Item $KIMENET | Format-Table FullName, Length -AutoSize }
"Interaktiv munkamenet: Enter-PSSession $SZERVER - kilepes: Exit-PSSession"
'@
$SZKRIPT['s01b_tartomany'] = @'
# 01b_tartomany.ps1 - SZERVER: tartomány létrehozása (AD DS + DNS). A végén magától újraindul.
# ===== VÁLTOZÓK =====
$TARTOMANY='ceg.local'                # a tartomány neve
$NETBIOS='CEG'                        # a rövid (NetBIOS) neve
$DSRM_JELSZO='Ceg2026!'               # helyreállítási (DSRM) jelszó
$SZINT='Win2025'                     # ha "a legmagasabb működési szint" kell (Server 2022-n: 'WinThreshold')
#$MASODIK_DC='Password123'            # ha a tartomány MÁR LÉTEZIK, és ez a gép a második tartományvezérlő - a tartományi rendszergazda jelszava
# ===== PARANCSOK - nem kell átírni =====
# [-] Szerepkörök telepítése
Install-WindowsFeature -Name AD-Domain-Services, DNS, GPMC -IncludeManagementTools | Format-Table Success, RestartNeeded, ExitCode -AutoSize
$DSRM = ConvertTo-SecureString $DSRM_JELSZO -AsPlainText -Force
$x = @{}
# [SZINT] Működési szint
if ($SZINT) { $x.ForestMode = $SZINT; $x.DomainMode = $SZINT }
# [MASODIK_DC] Második tartományvezérlő egy meglévő tartományba (a gép DNS-e az első vezérlő legyen)
if ($MASODIK_DC) {
    $cred = New-Object System.Management.Automation.PSCredential("$NETBIOS\Administrator", (ConvertTo-SecureString $MASODIK_DC -AsPlainText -Force))
    Install-ADDSDomainController -DomainName $TARTOMANY -Credential $cred -InstallDns -Force -SafeModeAdministratorPassword $DSRM
    exit
}
# [TARTOMANY NETBIOS DSRM_JELSZO] Új tartomány (a végén újraindul; utána belépés: NETBIOS\Administrator)
Install-ADDSForest -DomainName $TARTOMANY -DomainNetbiosName $NETBIOS -InstallDns -Force -SafeModeAdministratorPassword $DSRM @x
'@
$SZKRIPT['s02_felhasznalok'] = @'
# 02_felhasznalok.ps1 - SZERVER: OU-k, csoportok, felhasználók a tartományban. Újra is futtatható.
# ===== VÁLTOZÓK =====
$FO_OU='Ceg'                          # a fő OU · ha a feladatban nincs ilyen: ''
# soronként egy OU:  OU: a tagjai szóközzel     (a csoportja magától elkészül: G_ + az OU neve; tag nélkül is jó)
#   ha a csoport neve más:  OU/csoport: tagok
$CSOPORTOK='Penzugy: kiss.anna nagy.bela
HR: szabo.eva
IT/G_Informatika: toth.adam
Gepek:'
$JELSZO='Ceg2026!'                    # mindenki jelszava
# "KINEK" alább: felhasználók vagy csoportok szóközzel, vagy: mindenki
$SORSZAMOZOTT='Diakok:diak:01-03'        # ha sorszámozott felhasználók kellenek - OU:előtag:tól-ig (diak01 ... diak05)
$CSV_FAJL='C:\dolgozok.csv'          # ha a felhasználók CSV-fájlból jönnek (a CSOPORTOK ekkor lehet üres: '')
$CSV_OSZLOP='3 4'                    # a CSV-hez: hányadik oszlop a bejelentkezési név, hányadik az OU
$CSV_TELJES='1 2'                    # a CSV-hez: hányadik oszlop(ok) adják a teljes nevet
$CSV_JEL=','                         # a CSV-hez: az elválasztó jel
$CSV_TARTALOM='Vezeteknev,Keresztnev,Felhasznalonev,Osztaly
Kovács,Éva,kovacs.eva,Marketing
Varga,Péter,varga.peter,HR'              # ha a CSV-t is a szkriptnek kell létrehoznia (első sor a fejléc)
$TELJES_NEVEK='kiss.anna:Kiss Anna
nagy.bela:Nagy Béla
szabo.eva:Szabó Éva'                 # ha teljes név is kell - soronként bejelentkezési név:teljes név
$KULON_JELSZO='kiss.anna:Titok2026!'  # ha valakinek más a jelszava - soronként felhasználó:jelszó (a neve ne legyen benne)
$PLUSZ_CSOPORT='G_Vezetok: kiss.anna G_HR'  # ha még egy csoport kell, amelyik nem egy OU-é - csoport: KIK
$SOHA_NEM_JAR_LE='G_Penzugy'          # ha a jelszó soha nem jár le - KINEK
$JELSZO_FIX='nagy.bela'                   # ha a jelszavát NEM változtathatja meg - KINEK
$RENDSZERGAZDA='toth.adam'           # ha tartományi rendszergazda is legyen - KINEK
$CSAK_GEP='nagy.bela:KLIENS-01'      # ha csak egy megadott gépre léphet be - felhasználó:gép (több gép vesszővel)
$FIOK_VEGE='2027-06-30 szabo.eva'    # ha a fiók egy napon megszűnik - dátum, utána KINEK
$LETILTVA='diak03'                # ha a fiók legyen letiltva - KINEK
$ELSO_CSERE='diak01 diak02'               # ha első belépéskor jelszót kell cserélni - KINEK
$LOMTAR='igen'                       # ha az AD lomtár (Recycle Bin) is kell (nem kapcsolható vissza)
# ===== PARANCSOK - nem kell átírni =====
# [-] A tartomány adatai és a segédek
$DN = (Get-ADDomain).DistinguishedName; $TART = (Get-ADDomain).DNSRoot
$GYOKER = if ($FO_OU) { "OU=$FO_OU,$DN" } else { $DN }
$JEL = ConvertTo-SecureString $JELSZO -AsPlainText -Force
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
function ou($Nev, $Hova) {
    if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$Nev'" -SearchBase $Hova -SearchScope OneLevel)) { New-ADOrganizationalUnit -Name $Nev -Path $Hova }
}
function csoport($Nev, $Hova) {
    if (-not (Get-ADGroup -Filter "Name -eq '$Nev'")) { New-ADGroup -Name $Nev -GroupScope Global -GroupCategory Security -Path $Hova }
}
function kik($K) {                                 # felhasználó, csoport vagy mindenki -> bejelentkezési nevek
    foreach ($n in szavak $K) {
        if ($n -eq 'mindenki') { Get-ADUser -Filter * -SearchBase $GYOKER | ForEach-Object SamAccountName | Where-Object { $_ -notin 'Administrator', 'Guest', 'krbtgt' } }
        elseif (Get-ADGroup -Filter "Name -eq '$n'") { Get-ADGroupMember -Identity $n -Recursive | ForEach-Object SamAccountName }
        else { $n }
    }
}
$NEVEK = @{}                                       # bejelentkezési név -> teljes név
function felhasznalo($Login, $Ou, $Csoport) {
    if (-not (Get-ADUser -Filter "SamAccountName -eq '$Login'")) {
        $T = if ($NEVEK[$Login]) { $NEVEK[$Login] } else { $Login }
        $x = @{}; if ($T -match ' ') { $x.Surname, $x.GivenName = $T -split ' ', 2 }
        New-ADUser -Name $T -DisplayName $T -SamAccountName $Login -UserPrincipalName "$Login@$TART" -Path $Ou -AccountPassword $JEL -Enabled $true @x
    }
    Add-ADGroupMember -Identity $Csoport -Members $Login
}
# [TELJES_NEVEK] Teljes nevek
foreach ($s in sorok $TELJES_NEVEK) { $l, $t = $s -split ':', 2; $NEVEK[$l.Trim()] = $t.Trim() }
# [FO_OU CSOPORTOK JELSZO] OU-k, csoportok, tagok
if ($FO_OU) { ou $FO_OU $DN }
foreach ($s in sorok $CSOPORTOK) {
    $o, $t = $s -split ':', 2; $o, $cs = $o.Trim() -split '/'
    if (-not $cs) { $cs = "G_$o" }
    ou $o $GYOKER; csoport $cs "OU=$o,$GYOKER"
    foreach ($l in szavak $t) { felhasznalo $l "OU=$o,$GYOKER" $cs }
}
# [SORSZAMOZOTT] Sorszámozott felhasználók
foreach ($s in sorok $SORSZAMOZOTT) {
    $o, $e, $ti = $s -split ':'; $tol, $ig = $ti -split '-'
    ou $o $GYOKER; csoport "G_$o" "OU=$o,$GYOKER"
    foreach ($i in [int]$tol..[int]$ig) { felhasznalo ($e + $i.ToString("D$($tol.Length)")) "OU=$o,$GYOKER" "G_$o" }
}
# [CSV_FAJL CSV_OSZLOP CSV_TELJES CSV_JEL CSV_TARTALOM] Felhasználók CSV-ből; minden új OU a csoportjával együtt elkészül
if ($CSV_TARTALOM) { if (-not $CSV_FAJL) { $CSV_FAJL = 'C:\dolgozok.csv' }; if (-not (Test-Path (Split-Path $CSV_FAJL))) { New-Item -ItemType Directory -Path (Split-Path $CSV_FAJL) -Force | Out-Null }; $CSV_TARTALOM | Out-File $CSV_FAJL -Encoding UTF8 }
if ($CSV_FAJL) {
    if (-not $CSV_JEL) { $CSV_JEL = ',' }
    if (-not $CSV_OSZLOP) { $CSV_OSZLOP = '3 4' }
    $lo, $oo = -split $CSV_OSZLOP
    foreach ($d in Import-Csv $CSV_FAJL -Delimiter $CSV_JEL -Encoding UTF8) {
        $m = @($d.PSObject.Properties | ForEach-Object { "$($_.Value)".Trim() })          # a sor mezői: $m[0], $m[1], ...
        $l = $m[$lo - 1]; $o = $m[$oo - 1]
        if ($CSV_TELJES) { $NEVEK[$l] = (-split $CSV_TELJES | ForEach-Object { $m[$_ - 1] }) -join ' ' }
        ou $o $GYOKER; csoport "G_$o" "OU=$o,$GYOKER"
        felhasznalo $l "OU=$o,$GYOKER" "G_$o"
    }
}
# [KULON_JELSZO] Eltérő jelszavak
foreach ($s in sorok $KULON_JELSZO) { $l, $j = $s -split ':', 2; Set-ADAccountPassword -Identity $l -Reset -NewPassword (ConvertTo-SecureString $j -AsPlainText -Force) }
# [PLUSZ_CSOPORT] Külön csoport, bármelyik OU tagjaival
foreach ($s in sorok $PLUSZ_CSOPORT) { $cs, $t = $s -split ':', 2; csoport $cs $GYOKER; Add-ADGroupMember -Identity $cs -Members @(kik $t) }
# [SOHA_NEM_JAR_LE] A jelszó soha nem jár le
foreach ($l in kik $SOHA_NEM_JAR_LE) { Set-ADUser -Identity $l -PasswordNeverExpires $true }
# [JELSZO_FIX] A jelszavát nem változtathatja meg
foreach ($l in kik $JELSZO_FIX) { Set-ADUser -Identity $l -CannotChangePassword $true }
# [RENDSZERGAZDA] Tartományi rendszergazda
foreach ($l in kik $RENDSZERGAZDA) { Add-ADGroupMember -Identity 'Domain Admins' -Members $l }
# [CSAK_GEP] Csak a megadott gépre léphet be
foreach ($s in sorok $CSAK_GEP) { $l, $g = $s -split ':', 2; Set-ADUser -Identity $l -LogonWorkstations $g.Trim() }
# [FIOK_VEGE] A fiók lejár egy napon
if ($FIOK_VEGE) { $nap, $k = $FIOK_VEGE -split ' ', 2; foreach ($l in kik $k) { Set-ADAccountExpiration -Identity $l -DateTime ([datetime]$nap).AddDays(1) } }      # a megadott nap végéig érvényes
# [LETILTVA] Letiltott fiók
foreach ($l in kik $LETILTVA) { Disable-ADAccount -Identity $l }
# [ELSO_CSERE] Első belépéskor kötelező jelszócsere
foreach ($l in kik $ELSO_CSERE) { Set-ADUser -Identity $l -ChangePasswordAtLogon $true }
# [LOMTAR] AD lomtár bekapcsolása
if ($LOMTAR -and -not (Get-ADOptionalFeature -Identity 'Recycle Bin Feature').EnabledScopes) { Enable-ADOptionalFeature -Identity 'Recycle Bin Feature' -Scope ForestOrConfigurationSet -Target $TART -Confirm:$false }
# [-] Ellenőrzés
'== ELLENORZES =='
Get-ADUser -Filter * -SearchBase $GYOKER -Properties MemberOf, PasswordNeverExpires, LogonWorkstations |
    Format-Table SamAccountName, Name, Enabled, PasswordNeverExpires, @{n='OU'; e={($_.DistinguishedName -split ',')[1]}}, @{n='Csoportok'; e={($_.MemberOf | ForEach-Object { ($_ -split ',')[0] -replace 'CN=' }) -join ' '}}, LogonWorkstations -AutoSize
'@
$SZKRIPT['s03_szabalyok'] = @'
# 03_szabalyok.ps1 - SZERVER: jelszóházirend, zárolás, belépési idő, tiltások csoportházirenddel (GPO). Újra is futtatható.
# ===== VÁLTOZÓK =====
$MINHOSSZ=8                           # a jelszó legalább ennyi karakter (mindenkinek)
$BONYOLULT='igen'                    # ha a jelszó legyen összetett: 'igen' · ha a feladat szerint NE legyen az: 'nem'
$ELOZMENY=5                          # ha az utolsó ennyi jelszó nem használható újra
$MAXKOR=60                           # ha a jelszó ennyi nap után lejár
$ZAROLAS='3 30'                      # ha rossz jelszavak után zárolni kell - hány hiba, hány percre
$CSAK_CSOPORT='G_Informatika'            # ha egy csoportnak KÜLÖN jelszóhossz kell (PSO) - csoport
$CSAK_HOSSZ=12                       # - annak a csoportnak ennyi karakter
$BELEPESI_IDO='G_HR:Wk0800-1600
nagy.bela:Al0600-2200'               # ha csak ekkor léphet be - KI:nap+idő (Wk = hétköznap, Wd = hétvége, Al = minden nap)
$TILTOTT_WEB='HR_Bongeszes:HR:facebook.com youtube.com'  # ha az Edge-ben oldalakat kell tiltani - GPO neve:OU:címek (minden oldal: *)
$TILTASOK='HR_Korlat:HR:vezerlopult parancssor regedit feladatkezelo futtatas usb'  # ha nem állíthat rendszerbeállítást - GPO neve:OU:mit (vezerlopult parancssor regedit feladatkezelo futtatas usb)
$TUZFAL_GPO='Tuzfal_Be'              # ha minden gépen GPO-ból kell bekapcsolni a tűzfalat - a GPO neve
# ===== PARANCSOK - nem kell átírni =====
# [-] A tartomány adatai és a segédek
$DN = (Get-ADDomain).DistinguishedName; $TART = (Get-ADDomain).DNSRoot
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
function kik($K) {                                 # felhasználó vagy csoport -> bejelentkezési nevek
    foreach ($n in szavak $K) { if (Get-ADGroup -Filter "Name -eq '$n'") { Get-ADGroupMember -Identity $n -Recursive | ForEach-Object SamAccountName } else { $n } }
}
function gpo($Nev, $Ou) {                          # GPO létrehozása és kötése az OU-ra (vagy a tartományra)
    $cel = if ($Ou) { (Get-ADOrganizationalUnit -Filter "Name -eq '$Ou'" | Select-Object -First 1).DistinguishedName } else { $DN }
    if (-not (Get-GPO -Name $Nev -ErrorAction SilentlyContinue)) { New-GPO -Name $Nev | New-GPLink -Target $cel | Out-Null }
}
# [MINHOSSZ] Tartományi jelszóházirend
Set-ADDefaultDomainPasswordPolicy -Identity $TART -MinPasswordLength $MINHOSSZ
# [BONYOLULT] Összetett jelszó
if ($BONYOLULT) { Set-ADDefaultDomainPasswordPolicy -Identity $TART -ComplexityEnabled ($BONYOLULT -eq 'igen') }
# [ELOZMENY] Jelszó-előzmény
if ($ELOZMENY) { Set-ADDefaultDomainPasswordPolicy -Identity $TART -PasswordHistoryCount $ELOZMENY }
# [MAXKOR] A jelszó lejárata
if ($MAXKOR) { Set-ADDefaultDomainPasswordPolicy -Identity $TART -MaxPasswordAge "$MAXKOR.00:00:00" }
# [ZAROLAS] Zárolás rossz jelszavak után (feloldás: Unlock-ADAccount NÉV)
if ($ZAROLAS) {
    $hiba, $perc = -split $ZAROLAS; $ido = New-TimeSpan -Minutes $perc
    Set-ADDefaultDomainPasswordPolicy -Identity $TART -LockoutThreshold $hiba -LockoutDuration $ido -LockoutObservationWindow $ido
}
# [CSAK_CSOPORT CSAK_HOSSZ] Külön jelszóházirend egy csoportnak (PSO): felülírja a tartományit
if ($CSAK_CSOPORT) {
    $p = "PSO_$CSAK_CSOPORT"
    if (-not (Get-ADFineGrainedPasswordPolicy -Filter "Name -eq '$p'")) {
        New-ADFineGrainedPasswordPolicy -Name $p -Precedence 10 -MinPasswordLength $CSAK_HOSSZ -ComplexityEnabled $true
        Add-ADFineGrainedPasswordPolicySubject -Identity $p -Subjects $CSAK_CSOPORT
    }
}
# [BELEPESI_IDO] Belépési idő: 21 bájt, vasárnaptól, UTC szerint - a szkript a helyi időből számolja át
foreach ($s in sorok $BELEPESI_IDO) {
    $k, $ido = $s -split ':', 2
    $m = [regex]::Match($ido.Trim(), '^(\D+)(\d\d)\d\d-(\d\d)\d\d$'); $tol = [int]$m.Groups[2].Value; $ig = [int]$m.Groups[3].Value
    $napok = switch ($m.Groups[1].Value) { 'Wk' { 1..5 } 'Wd' { 0, 6 } default { 0..6 } }
    $elt = [int][TimeZoneInfo]::Local.GetUtcOffset((Get-Date)).TotalHours
    $ora = New-Object byte[] 21
    foreach ($n in $napok) { for ($h = $tol; $h -lt $ig; $h++) { $i = ($n * 24 + $h - $elt + 168) % 168; $ora[$i -shr 3] = $ora[$i -shr 3] -bor (1 -shl ($i % 8)) } }
    foreach ($l in kik $k) { Set-ADUser -Identity $l -Replace @{ logonHours = [byte[]]$ora } }
    "$s -> $($ora -join ',')"
}
# [TILTOTT_WEB] Weboldalak tiltása az Edge-ben
foreach ($s in sorok $TILTOTT_WEB) {
    $g, $ou, $cimek = $s -split ':', 3; gpo $g $ou; $i = 0
    foreach ($c in szavak $cimek) { $i++; Set-GPRegistryValue -Name $g -Key 'HKCU\Software\Policies\Microsoft\Edge\URLBlocklist' -ValueName "$i" -Type String -Value $c | Out-Null }
}
# [TILTASOK] Vezérlőpult, parancssor, regedit, Feladatkezelő, Futtatás, USB-tár tiltása
$KULCS = @{
    vezerlopult    = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer', 'NoControlPanel', 1
    parancssor     = 'HKCU\Software\Policies\Microsoft\Windows\System', 'DisableCMD', 2      # 2: az ablak tiltva, de a bejelentkezési szkript lefut (1-nél az sem)
    regedit        = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\System', 'DisableRegistryTools', 1
    feladatkezelo  = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\System', 'DisableTaskMgr', 1
    futtatas       = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer', 'NoRun', 1
    usb            = 'HKCU\Software\Policies\Microsoft\Windows\RemovableStorageDevices', 'Deny_All', 1
}
foreach ($s in sorok $TILTASOK) {
    $g, $ou, $mit = $s -split ':', 3; gpo $g $ou
    foreach ($t in szavak $mit) { Set-GPRegistryValue -Name $g -Key $KULCS[$t][0] -ValueName $KULCS[$t][1] -Type DWord -Value $KULCS[$t][2] | Out-Null }
}
# [TUZFAL_GPO] Tűzfal bekapcsolása minden gépen, mindhárom profilon
if ($TUZFAL_GPO) { gpo $TUZFAL_GPO ''; Set-NetFirewallProfile -PolicyStore "$TART\$TUZFAL_GPO" -Profile Domain, Private, Public -Enabled True }
# [-] Ellenőrzés
'== ELLENORZES =='
Get-ADDefaultDomainPasswordPolicy | Format-List MinPasswordLength, ComplexityEnabled, PasswordHistoryCount, MaxPasswordAge, LockoutThreshold, LockoutDuration
Get-ADFineGrainedPasswordPolicy -Filter * | Format-Table Name, MinPasswordLength, AppliesTo -AutoSize
foreach ($g in Get-GPO -All | Where-Object DisplayName -notlike 'Default Domain*') {
    [xml]$x = Get-GPOReport -Guid $g.Id -ReportType Xml
    "GPO: $($g.DisplayName) -> " + (@($x.GPO.LinksTo | ForEach-Object SOMPath) -join ', ')
}
'@
$SZKRIPT['s07_mappak'] = @'
# 07_mappak.ps1 - SZERVER: mappák, NTFS-jogok, megosztás, kvóta, fájlszűrés, meghajtók. Újra is futtatható.
# ===== VÁLTOZÓK =====
# soronként egy mappa:  mappa | KI:jog KI:jog | megosztás neve
#   KI = csoport, felhasználó vagy mindenki · jog: M = írhatja, RX = csak olvassa, F = teljes · akit nem írsz oda, az nem fér hozzá
#   megosztás neve: - = nincs megosztva · ha $ a vége (Penzugy$), akkor rejtett
$MAPPAK='F:\Ceg\Penzugy | G_Penzugy:M | Penzugy$
F:\Ceg\HR | G_HR:M G_Penzugy:RX | HR
F:\Ceg\Kozos | mindenki:M | Kozos
F:\Ceg\Belso | G_Vezetok:F | -'
$MEGOSZTASI_JOG='Everyone:Full'       # KI:Full, KI:Change vagy KI:Read (a tényleges jogot az NTFS adja)
#$ACL_MOD='igen'                      # ha a feladat kifejezetten Get-Acl / Set-Acl használatát kéri (icacls helyett)
$TESZTFAJL=3                        # ha ennyi tesztfájl kell minden mappába
$CSAK_LATHATO='Kozos'                # ha a megosztásban mindenki csak azt lássa, amihez joga van - megosztás neve
$TILTOTT_FAJLOK='Kozos:mp3 mp4 exe'  # ha bizonyos fájltípusok tiltva vannak - megosztás neve:kiterjesztések
$KVOTA_MAPPA='F:\Ceg\Penzugy:500'    # ha EGY MAPPA mérete korlátozott - mappa:MB
$PUHA_KVOTA='F:\Ceg\HR:300'          # ha a korlát csak figyelmeztessen, ne tiltson - mappa:MB
$KVOTA_FELH='F:diak01 diak02:7:10'     # ha FELHASZNÁLÓNKÉNT van korlát egy meghajtón - betű:KIK:figyelmeztetés MB:korlát MB
$HOME_MAPPA='F:\Homes | H | mindenki'  # ha mindenkinek saját (home) mappa kell meghajtóként - hová | betű | KINEK
$HOME_KVOTA=100                      # ha minden home mappa legfeljebb ennyi MB lehet (a később létrejövők is)
$MEGHAJTO='K:Kozos'                  # ha egy megosztás belépéskor mindenkinél meghajtóként jelenjen meg - betű:megosztás neve
$MEGHAJTO_CIMKE='Közös'              # - ha a meghajtónak saját neve is legyen a Fájlkezelőben
$VANDORPROFIL='F:\Profilok'          # ha a felhasználók profilja a szerveren legyen (roaming) - mappa
$ARNYEK='F'                          # ha árnyékmásolat (korábbi verziók) kell egy meghajtóra - betű
#$JOGPROBA='kiss.anna:Ceg2026!'       # ha a jogokat a felhasználók nevében kell kipróbálni, belépés nélkül - felhasználó:jelszó (több is szóközzel)
# ===== PARANCSOK - nem kell átírni =====
# [-] Segédek
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
$TARTOMANYI = (Get-CimInstance Win32_ComputerSystem).PartOfDomain
$MINDENKI = if ($TARTOMANYI) { 'Domain Users' } else { 'Users' }
$ALAP = 'Administrators:(OI)(CI)F', 'SYSTEM:(OI)(CI)F'        # ők mindig teljes joggal
function kik($K) {                                 # felhasználó, csoport vagy mindenki -> bejelentkezési nevek
    foreach ($n in szavak $K) {
        if (-not $TARTOMANYI) { $n }
        elseif ($n -eq 'mindenki') { Get-ADUser -Filter * | ForEach-Object SamAccountName | Where-Object { $_ -notin 'Administrator', 'Guest', 'krbtgt' } }
        elseif (Get-ADGroup -Filter "Name -eq '$n'") { Get-ADGroupMember -Identity $n -Recursive | ForEach-Object SamAccountName }
        else { $n }
    }
}
function megoszt($Nev, $Ut, $Jog) {                # megosztás (ha már van ilyen nevű, lecseréli)
    if (Get-SmbShare -Name $Nev -ErrorAction SilentlyContinue) { Remove-SmbShare -Name $Nev -Force }
    $k, $j = $Jog -split ':'; $x = @{ "${j}Access" = $k }
    New-SmbShare -Name $Nev -Path $Ut @x | Out-Null
}
function fsrm { if (-not (Get-WindowsFeature FS-Resource-Manager).Installed) { Install-WindowsFeature -Name FS-Resource-Manager -IncludeManagementTools | Out-Null } }
function szet($s) { $i = $s.LastIndexOf(':'); $s.Substring(0, $i).Trim(); $s.Substring($i + 1).Trim() }     # 'C:\Mappa:500' -> mappa, szám
if (-not $TARTOMANYI) { Set-NetConnectionProfile -NetworkCategory Private; Enable-NetFirewallRule -DisplayGroup 'File and Printer Sharing' }
# [MAPPAK MEGOSZTASI_JOG] Mappák, jogok (öröklődés ki, a fájlok és almappák öröklik), megosztás
foreach ($s in sorok $MAPPAK) {
    $ut, $jogok, $nev = $s -split '\|' | ForEach-Object { $_.Trim() }
    New-Item -ItemType Directory -Path $ut -Force | Out-Null
    $PAR = @(foreach ($j in szavak $jogok) { $k, $jog = $j -split ':'; if ($k -eq 'mindenki') { $k = $MINDENKI }; , @($k, $jog) })
    # [ACL_MOD]
    if ($ACL_MOD) {
        $acl = Get-Acl $ut; $acl.SetAccessRuleProtection($true, $true); Set-Acl -Path $ut -AclObject $acl      # öröklődés ki, a meglévő jogok maradnak
        $acl = Get-Acl $ut; $acl.PurgeAccessRules([System.Security.Principal.NTAccount]'BUILTIN\Users')        # a Users ki
        foreach ($p in $PAR) {
            $r = @{ F = 'FullControl'; M = 'Modify'; RX = 'ReadAndExecute' }[$p[1]]
            $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($p[0], $r, 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
        }
        Set-Acl -Path $ut -AclObject $acl
    }
    if (-not $ACL_MOD) { icacls $ut /inheritance:r /grant:r $ALAP @($PAR | ForEach-Object { "$($_[0]):(OI)(CI)$($_[1])" }) | Out-Null }
    if ($nev -and $nev -ne '-') { megoszt $nev $ut $MEGOSZTASI_JOG }
    # [TESZTFAJL]
    if ($TESZTFAJL) { foreach ($i in 1..$TESZTFAJL) { Get-Date | Out-File "$ut\adat_$i.txt" } }
}
# [CSAK_LATHATO] Hozzáférés-alapú listázás
foreach ($n in szavak $CSAK_LATHATO) { Set-SmbShare -Name $n -FolderEnumerationMode AccessBased -Force }
# [TILTOTT_FAJLOK] Fájlszűrés (FSRM)
foreach ($s in sorok $TILTOTT_FAJLOK) {
    fsrm; $n, $t = $s -split ':', 2; $ut = (Get-SmbShare -Name $n.Trim()).Path; $cs = "Tiltott - $n"
    if (Get-FsrmFileScreen -Path $ut -ErrorAction SilentlyContinue) { Remove-FsrmFileScreen -Path $ut -Confirm:$false }
    if (Get-FsrmFileGroup -Name $cs -ErrorAction SilentlyContinue) { Remove-FsrmFileGroup -Name $cs -Confirm:$false }
    New-FsrmFileGroup -Name $cs -IncludePattern @(-split $t | ForEach-Object { "*.$_" }) | Out-Null
    New-FsrmFileScreen -Path $ut -IncludeGroup $cs -Active | Out-Null
}
# [KVOTA_MAPPA] Kemény kvóta egy mappára (FSRM)
foreach ($s in sorok $KVOTA_MAPPA) {
    fsrm; $ut, $mb = szet $s
    if (Get-FsrmQuota -Path $ut -ErrorAction SilentlyContinue) { Remove-FsrmQuota -Path $ut -Confirm:$false }
    New-FsrmQuota -Path $ut -Size ([int]$mb * 1MB) | Out-Null
}
# [PUHA_KVOTA] Puha kvóta: csak figyelmeztet
foreach ($s in sorok $PUHA_KVOTA) {
    fsrm; $ut, $mb = szet $s
    if (Get-FsrmQuota -Path $ut -ErrorAction SilentlyContinue) { Remove-FsrmQuota -Path $ut -Confirm:$false }
    New-FsrmQuota -Path $ut -Size ([int]$mb * 1MB) -SoftLimit | Out-Null
}
# [KVOTA_FELH] Lemezkvóta felhasználónként (NTFS)
foreach ($s in sorok $KVOTA_FELH) {
    $b, $k, $figy, $max = $s -split ':'
    fsutil quota enforce "${b}:"
    foreach ($l in kik $k) { fsutil quota modify "${b}:" ([int]$figy * 1MB) ([int]$max * 1MB) $l }
    fsutil quota query "${b}:"
}
# [HOME_MAPPA] Saját mappa mindenkinek: csak ő (és a rendszergazda) látja, belépéskor meghajtóként megjelenik
if ($HOME_MAPPA) {
    $hut, $hb, $hk = $HOME_MAPPA -split '\|' | ForEach-Object { $_.Trim() }; $hm = Split-Path $hut -Leaf
    New-Item -ItemType Directory -Path $hut -Force | Out-Null
    icacls $hut /inheritance:r /grant:r $ALAP | Out-Null
    megoszt $hm $hut 'Everyone:Full'
    foreach ($l in kik $hk) {
        New-Item -ItemType Directory -Path "$hut\$l" -Force | Out-Null
        icacls "$hut\$l" /grant:r "${l}:(OI)(CI)F" | Out-Null
        Set-ADUser -Identity $l -HomeDirectory "\\$env:COMPUTERNAME\$hm\$l" -HomeDrive "${hb}:"
    }
}
# [HOME_KVOTA] Automatikus kvóta sablonnal: minden home mappára külön, a később létrejövőkre is
if ($HOME_KVOTA) {
    fsrm; $sb = "Home$HOME_KVOTA"
    if (-not (Get-FsrmQuotaTemplate -Name $sb -ErrorAction SilentlyContinue)) { New-FsrmQuotaTemplate -Name $sb -Size ($HOME_KVOTA * 1MB) | Out-Null }
    if (-not (Get-FsrmAutoQuota -Path $hut -ErrorAction SilentlyContinue)) { New-FsrmAutoQuota -Path $hut -Template $sb | Out-Null }
}
# [MEGHAJTO MEGHAJTO_CIMKE] Meghajtó mindenkinek bejelentkezési szkripttel (NETLOGON\meghajto.cmd)
if ($MEGHAJTO) {
    $b, $m = $MEGHAJTO -split ':'; $cmd = @("net use ${b}: \\$env:COMPUTERNAME\$m /persistent:no")
    if ($MEGHAJTO_CIMKE) { $cmd += "powershell -NoProfile -Command `"[Microsoft.Win32.Registry]::SetValue('HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\MountPoints2\##$env:COMPUTERNAME#$m', '_LabelFromReg', '$MEGHAJTO_CIMKE')`"" }
    Set-Content -Path "$((Get-SmbShare -Name NETLOGON).Path)\meghajto.cmd" -Value $cmd -Encoding Oem
    foreach ($l in kik 'mindenki') { Set-ADUser -Identity $l -ScriptPath 'meghajto.cmd' }
}
# [VANDORPROFIL] Vándorló profil: az első kijelentkezéskor jön létre a mappa
if ($VANDORPROFIL) {
    New-Item -ItemType Directory -Path $VANDORPROFIL -Force | Out-Null
    icacls $VANDORPROFIL /grant 'Domain Users:(OI)(CI)M' | Out-Null
    megoszt 'Profilok' $VANDORPROFIL 'Everyone:Full'
    foreach ($l in kik 'mindenki') { Set-ADUser -Identity $l -ProfilePath "\\$env:COMPUTERNAME\Profilok\$l" }
}
# [ARNYEK] Árnyékmásolat: hely (a meghajtó 10%-a) és egy másolat most
if ($ARNYEK) { vssadmin add shadowstorage "/for=${ARNYEK}:" "/on=${ARNYEK}:" /maxsize=10% | Out-Null; vssadmin create shadow "/for=${ARNYEK}:" }
# [JOGPROBA] A megosztásokat az ő nevükben nyitja meg: olvas és ír (eredmény: C:\jogteszt.csv)
if ($JOGPROBA) {
    $ER = @(); $dom = if ($TARTOMANYI) { $env:USERDOMAIN } else { $env:COMPUTERNAME }
    $CIMEK = @('localhost', $env:COMPUTERNAME, '127.0.0.1') + @((Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -ne '127.0.0.1').IPAddress)      # a szerver nevei: egy néven egyszerre csak egy felhasználó kapcsolódhat
    foreach ($fj in szavak $JOGPROBA) {
        $f, $j = $fj -split ':', 2; $g = ''
        foreach ($c in $CIMEK) {
            $uz = net use "\\$c\IPC$" "/user:$dom\$f" $j 2>&1 | Out-String
            if (-not $LASTEXITCODE) { $g = $c; break }
            if ($uz -notmatch '\b(53|64|67|1219)\b') { break }      # rossz jelszónál nem próbálja tovább, nehogy kizárja a fiókot
        }
        if (-not $g) { "HIBA: $f neveben nem sikerult kapcsolodni: $(($uz -split '\r?\n')[0])"; continue }
        $CIMEK = @($CIMEK | Where-Object { $_ -ne $g }) + $g            # a következő ember másik néven
        foreach ($s in sorok $MAPPAK) {
            $n = ($s -split '\|')[2].Trim(); if (-not $n -or $n -eq '-') { continue }
            $olv = $ir = 'nem'
            try { Get-ChildItem "\\$g\$n" -ErrorAction Stop | Out-Null; $olv = 'igen' } catch { }
            try { 'x' | Out-File "\\$g\$n\jogproba.tmp" -ErrorAction Stop; Remove-Item "\\$g\$n\jogproba.tmp" -Force; $ir = 'igen' } catch { }
            $ER += [pscustomobject]@{ Nev = $f; Megosztas = $n; Olvas = $olv; Ir = $ir }
            net use "\\$g\$n" /delete /y 2>&1 | Out-Null
        }
        net use "\\$g\IPC$" /delete /y 2>&1 | Out-Null
    }
    $ER | Export-Csv C:\jogteszt.csv -Delimiter ';' -NoTypeInformation -Encoding UTF8
}
# [-] Ellenőrzés
'== ELLENORZES =='
foreach ($s in sorok $MAPPAK) { icacls ($s -split '\|')[0].Trim() }
Get-SmbShare | Where-Object Path -notlike 'C:\Windows*' | Where-Object Path | Format-Table Name, Path, FolderEnumerationMode -AutoSize
if ((Get-WindowsFeature FS-Resource-Manager).Installed) {
    Get-FsrmQuota | Format-Table Path, @{n='MB'; e={$_.Size / 1MB}}, SoftLimit -AutoSize
    Get-FsrmAutoQuota | Format-Table Path, Template -AutoSize
    Get-FsrmFileScreen | Format-Table Path, IncludeGroup, Active -AutoSize
}
if ($TARTOMANYI) { Get-ADUser -Filter * -Properties HomeDrive, HomeDirectory, ScriptPath | Where-Object { $_.HomeDrive -or $_.ScriptPath } | Format-Table SamAccountName, HomeDrive, HomeDirectory, ScriptPath -AutoSize }
if ($JOGPROBA) { $ER | Format-Table -AutoSize }
'@
$SZKRIPT['s07_mappak_acl'] = @'
# 07_mappak.ps1 - SZERVER: mappák, NTFS-jogok, megosztás, kvóta, fájlszűrés, meghajtók. Újra is futtatható.
# ===== VÁLTOZÓK =====
# soronként egy mappa:  mappa | KI:jog KI:jog | megosztás neve
#   KI = csoport, felhasználó vagy mindenki · jog: M = írhatja, RX = csak olvassa, F = teljes · akit nem írsz oda, az nem fér hozzá
#   megosztás neve: - = nincs megosztva · ha $ a vége (Penzugy$), akkor rejtett
$MAPPAK='F:\Ceg\Acl | G_HR:M | Acl'
$MEGOSZTASI_JOG='Everyone:Change'       # KI:Full, KI:Change vagy KI:Read (a tényleges jogot az NTFS adja)
$ACL_MOD='igen'                      # ha a feladat kifejezetten Get-Acl / Set-Acl használatát kéri (icacls helyett)
#$TESZTFAJL=10                        # ha ennyi tesztfájl kell minden mappába
#$CSAK_LATHATO='Kozos'                # ha a megosztásban mindenki csak azt lássa, amihez joga van - megosztás neve
#$TILTOTT_FAJLOK='Kozos:mp3 mp4 exe'  # ha bizonyos fájltípusok tiltva vannak - megosztás neve:kiterjesztések
#$KVOTA_MAPPA='C:\Ceg\Penzugy:500'    # ha EGY MAPPA mérete korlátozott - mappa:MB
#$PUHA_KVOTA='C:\Ceg\HR:300'          # ha a korlát csak figyelmeztessen, ne tiltson - mappa:MB
#$KVOTA_FELH='F:Diak1 Diak2:7:10'     # ha FELHASZNÁLÓNKÉNT van korlát egy meghajtón - betű:KIK:figyelmeztetés MB:korlát MB
#$HOME_MAPPA='E:\Homes | H | mindenki'  # ha mindenkinek saját (home) mappa kell meghajtóként - hová | betű | KINEK
#$HOME_KVOTA=100                      # ha minden home mappa legfeljebb ennyi MB lehet (a később létrejövők is)
#$MEGHAJTO='K:Kozos'                  # ha egy megosztás belépéskor mindenkinél meghajtóként jelenjen meg - betű:megosztás neve
#$MEGHAJTO_CIMKE='Közös'              # - ha a meghajtónak saját neve is legyen a Fájlkezelőben
#$VANDORPROFIL='C:\Profilok'          # ha a felhasználók profilja a szerveren legyen (roaming) - mappa
#$ARNYEK='E'                          # ha árnyékmásolat (korábbi verziók) kell egy meghajtóra - betű
$JOGPROBA='kiss.anna:Titok2026! toth.adam:Ceg2026!'       # ha a jogokat a felhasználók nevében kell kipróbálni, belépés nélkül - felhasználó:jelszó (több is szóközzel)
# ===== PARANCSOK - nem kell átírni =====
# [-] Segédek
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
$TARTOMANYI = (Get-CimInstance Win32_ComputerSystem).PartOfDomain
$MINDENKI = if ($TARTOMANYI) { 'Domain Users' } else { 'Users' }
$ALAP = 'Administrators:(OI)(CI)F', 'SYSTEM:(OI)(CI)F'        # ők mindig teljes joggal
function kik($K) {                                 # felhasználó, csoport vagy mindenki -> bejelentkezési nevek
    foreach ($n in szavak $K) {
        if (-not $TARTOMANYI) { $n }
        elseif ($n -eq 'mindenki') { Get-ADUser -Filter * | ForEach-Object SamAccountName | Where-Object { $_ -notin 'Administrator', 'Guest', 'krbtgt' } }
        elseif (Get-ADGroup -Filter "Name -eq '$n'") { Get-ADGroupMember -Identity $n -Recursive | ForEach-Object SamAccountName }
        else { $n }
    }
}
function megoszt($Nev, $Ut, $Jog) {                # megosztás (ha már van ilyen nevű, lecseréli)
    if (Get-SmbShare -Name $Nev -ErrorAction SilentlyContinue) { Remove-SmbShare -Name $Nev -Force }
    $k, $j = $Jog -split ':'; $x = @{ "${j}Access" = $k }
    New-SmbShare -Name $Nev -Path $Ut @x | Out-Null
}
function fsrm { if (-not (Get-WindowsFeature FS-Resource-Manager).Installed) { Install-WindowsFeature -Name FS-Resource-Manager -IncludeManagementTools | Out-Null } }
function szet($s) { $i = $s.LastIndexOf(':'); $s.Substring(0, $i).Trim(); $s.Substring($i + 1).Trim() }     # 'C:\Mappa:500' -> mappa, szám
if (-not $TARTOMANYI) { Set-NetConnectionProfile -NetworkCategory Private; Enable-NetFirewallRule -DisplayGroup 'File and Printer Sharing' }
# [MAPPAK MEGOSZTASI_JOG] Mappák, jogok (öröklődés ki, a fájlok és almappák öröklik), megosztás
foreach ($s in sorok $MAPPAK) {
    $ut, $jogok, $nev = $s -split '\|' | ForEach-Object { $_.Trim() }
    New-Item -ItemType Directory -Path $ut -Force | Out-Null
    $PAR = @(foreach ($j in szavak $jogok) { $k, $jog = $j -split ':'; if ($k -eq 'mindenki') { $k = $MINDENKI }; , @($k, $jog) })
    # [ACL_MOD]
    if ($ACL_MOD) {
        $acl = Get-Acl $ut; $acl.SetAccessRuleProtection($true, $true); Set-Acl -Path $ut -AclObject $acl      # öröklődés ki, a meglévő jogok maradnak
        $acl = Get-Acl $ut; $acl.PurgeAccessRules([System.Security.Principal.NTAccount]'BUILTIN\Users')        # a Users ki
        foreach ($p in $PAR) {
            $r = @{ F = 'FullControl'; M = 'Modify'; RX = 'ReadAndExecute' }[$p[1]]
            $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($p[0], $r, 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
        }
        Set-Acl -Path $ut -AclObject $acl
    }
    if (-not $ACL_MOD) { icacls $ut /inheritance:r /grant:r $ALAP @($PAR | ForEach-Object { "$($_[0]):(OI)(CI)$($_[1])" }) | Out-Null }
    if ($nev -and $nev -ne '-') { megoszt $nev $ut $MEGOSZTASI_JOG }
    # [TESZTFAJL]
    if ($TESZTFAJL) { foreach ($i in 1..$TESZTFAJL) { Get-Date | Out-File "$ut\adat_$i.txt" } }
}
# [CSAK_LATHATO] Hozzáférés-alapú listázás
foreach ($n in szavak $CSAK_LATHATO) { Set-SmbShare -Name $n -FolderEnumerationMode AccessBased -Force }
# [TILTOTT_FAJLOK] Fájlszűrés (FSRM)
foreach ($s in sorok $TILTOTT_FAJLOK) {
    fsrm; $n, $t = $s -split ':', 2; $ut = (Get-SmbShare -Name $n.Trim()).Path; $cs = "Tiltott - $n"
    if (Get-FsrmFileScreen -Path $ut -ErrorAction SilentlyContinue) { Remove-FsrmFileScreen -Path $ut -Confirm:$false }
    if (Get-FsrmFileGroup -Name $cs -ErrorAction SilentlyContinue) { Remove-FsrmFileGroup -Name $cs -Confirm:$false }
    New-FsrmFileGroup -Name $cs -IncludePattern @(-split $t | ForEach-Object { "*.$_" }) | Out-Null
    New-FsrmFileScreen -Path $ut -IncludeGroup $cs -Active | Out-Null
}
# [KVOTA_MAPPA] Kemény kvóta egy mappára (FSRM)
foreach ($s in sorok $KVOTA_MAPPA) {
    fsrm; $ut, $mb = szet $s
    if (Get-FsrmQuota -Path $ut -ErrorAction SilentlyContinue) { Remove-FsrmQuota -Path $ut -Confirm:$false }
    New-FsrmQuota -Path $ut -Size ([int]$mb * 1MB) | Out-Null
}
# [PUHA_KVOTA] Puha kvóta: csak figyelmeztet
foreach ($s in sorok $PUHA_KVOTA) {
    fsrm; $ut, $mb = szet $s
    if (Get-FsrmQuota -Path $ut -ErrorAction SilentlyContinue) { Remove-FsrmQuota -Path $ut -Confirm:$false }
    New-FsrmQuota -Path $ut -Size ([int]$mb * 1MB) -SoftLimit | Out-Null
}
# [KVOTA_FELH] Lemezkvóta felhasználónként (NTFS)
foreach ($s in sorok $KVOTA_FELH) {
    $b, $k, $figy, $max = $s -split ':'
    fsutil quota enforce "${b}:"
    foreach ($l in kik $k) { fsutil quota modify "${b}:" ([int]$figy * 1MB) ([int]$max * 1MB) $l }
    fsutil quota query "${b}:"
}
# [HOME_MAPPA] Saját mappa mindenkinek: csak ő (és a rendszergazda) látja, belépéskor meghajtóként megjelenik
if ($HOME_MAPPA) {
    $hut, $hb, $hk = $HOME_MAPPA -split '\|' | ForEach-Object { $_.Trim() }; $hm = Split-Path $hut -Leaf
    New-Item -ItemType Directory -Path $hut -Force | Out-Null
    icacls $hut /inheritance:r /grant:r $ALAP | Out-Null
    megoszt $hm $hut 'Everyone:Full'
    foreach ($l in kik $hk) {
        New-Item -ItemType Directory -Path "$hut\$l" -Force | Out-Null
        icacls "$hut\$l" /grant:r "${l}:(OI)(CI)F" | Out-Null
        Set-ADUser -Identity $l -HomeDirectory "\\$env:COMPUTERNAME\$hm\$l" -HomeDrive "${hb}:"
    }
}
# [HOME_KVOTA] Automatikus kvóta sablonnal: minden home mappára külön, a később létrejövőkre is
if ($HOME_KVOTA) {
    fsrm; $sb = "Home$HOME_KVOTA"
    if (-not (Get-FsrmQuotaTemplate -Name $sb -ErrorAction SilentlyContinue)) { New-FsrmQuotaTemplate -Name $sb -Size ($HOME_KVOTA * 1MB) | Out-Null }
    if (-not (Get-FsrmAutoQuota -Path $hut -ErrorAction SilentlyContinue)) { New-FsrmAutoQuota -Path $hut -Template $sb | Out-Null }
}
# [MEGHAJTO MEGHAJTO_CIMKE] Meghajtó mindenkinek bejelentkezési szkripttel (NETLOGON\meghajto.cmd)
if ($MEGHAJTO) {
    $b, $m = $MEGHAJTO -split ':'; $cmd = @("net use ${b}: \\$env:COMPUTERNAME\$m /persistent:no")
    if ($MEGHAJTO_CIMKE) { $cmd += "powershell -NoProfile -Command `"[Microsoft.Win32.Registry]::SetValue('HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\MountPoints2\##$env:COMPUTERNAME#$m', '_LabelFromReg', '$MEGHAJTO_CIMKE')`"" }
    Set-Content -Path "$((Get-SmbShare -Name NETLOGON).Path)\meghajto.cmd" -Value $cmd -Encoding Oem
    foreach ($l in kik 'mindenki') { Set-ADUser -Identity $l -ScriptPath 'meghajto.cmd' }
}
# [VANDORPROFIL] Vándorló profil: az első kijelentkezéskor jön létre a mappa
if ($VANDORPROFIL) {
    New-Item -ItemType Directory -Path $VANDORPROFIL -Force | Out-Null
    icacls $VANDORPROFIL /grant 'Domain Users:(OI)(CI)M' | Out-Null
    megoszt 'Profilok' $VANDORPROFIL 'Everyone:Full'
    foreach ($l in kik 'mindenki') { Set-ADUser -Identity $l -ProfilePath "\\$env:COMPUTERNAME\Profilok\$l" }
}
# [ARNYEK] Árnyékmásolat: hely (a meghajtó 10%-a) és egy másolat most
if ($ARNYEK) { vssadmin add shadowstorage "/for=${ARNYEK}:" "/on=${ARNYEK}:" /maxsize=10% | Out-Null; vssadmin create shadow "/for=${ARNYEK}:" }
# [JOGPROBA] A megosztásokat az ő nevükben nyitja meg: olvas és ír (eredmény: C:\jogteszt.csv)
if ($JOGPROBA) {
    $ER = @(); $dom = if ($TARTOMANYI) { $env:USERDOMAIN } else { $env:COMPUTERNAME }
    $CIMEK = @('localhost', $env:COMPUTERNAME, '127.0.0.1') + @((Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -ne '127.0.0.1').IPAddress)      # a szerver nevei: egy néven egyszerre csak egy felhasználó kapcsolódhat
    foreach ($fj in szavak $JOGPROBA) {
        $f, $j = $fj -split ':', 2; $g = ''
        foreach ($c in $CIMEK) {
            $uz = net use "\\$c\IPC$" "/user:$dom\$f" $j 2>&1 | Out-String
            if (-not $LASTEXITCODE) { $g = $c; break }
            if ($uz -notmatch '\b(53|64|67|1219)\b') { break }      # rossz jelszónál nem próbálja tovább, nehogy kizárja a fiókot
        }
        if (-not $g) { "HIBA: $f neveben nem sikerult kapcsolodni: $(($uz -split '\r?\n')[0])"; continue }
        $CIMEK = @($CIMEK | Where-Object { $_ -ne $g }) + $g            # a következő ember másik néven
        foreach ($s in sorok $MAPPAK) {
            $n = ($s -split '\|')[2].Trim(); if (-not $n -or $n -eq '-') { continue }
            $olv = $ir = 'nem'
            try { Get-ChildItem "\\$g\$n" -ErrorAction Stop | Out-Null; $olv = 'igen' } catch { }
            try { 'x' | Out-File "\\$g\$n\jogproba.tmp" -ErrorAction Stop; Remove-Item "\\$g\$n\jogproba.tmp" -Force; $ir = 'igen' } catch { }
            $ER += [pscustomobject]@{ Nev = $f; Megosztas = $n; Olvas = $olv; Ir = $ir }
            net use "\\$g\$n" /delete /y 2>&1 | Out-Null
        }
        net use "\\$g\IPC$" /delete /y 2>&1 | Out-Null
    }
    $ER | Export-Csv C:\jogteszt.csv -Delimiter ';' -NoTypeInformation -Encoding UTF8
}
# [-] Ellenőrzés
'== ELLENORZES =='
foreach ($s in sorok $MAPPAK) { icacls ($s -split '\|')[0].Trim() }
Get-SmbShare | Where-Object Path -notlike 'C:\Windows*' | Where-Object Path | Format-Table Name, Path, FolderEnumerationMode -AutoSize
if ((Get-WindowsFeature FS-Resource-Manager).Installed) {
    Get-FsrmQuota | Format-Table Path, @{n='MB'; e={$_.Size / 1MB}}, SoftLimit -AutoSize
    Get-FsrmAutoQuota | Format-Table Path, Template -AutoSize
    Get-FsrmFileScreen | Format-Table Path, IncludeGroup, Active -AutoSize
}
if ($TARTOMANYI) { Get-ADUser -Filter * -Properties HomeDrive, HomeDirectory, ScriptPath | Where-Object { $_.HomeDrive -or $_.ScriptPath } | Format-Table SamAccountName, HomeDrive, HomeDirectory, ScriptPath -AutoSize }
if ($JOGPROBA) { $ER | Format-Table -AutoSize }
'@
$SZKRIPT['s08_dns'] = @'
# 08_dns.ps1 - SZERVER: DNS-zóna, rekordok, fordított zóna, továbbítók. Újra is futtatható.
# ===== VÁLTOZÓK =====
$TARTOMANY='ceg.local'                # a zóna neve (a tartományé magától létrejött, ha nincs még ilyen, elkészül)
# soronként név:IP - az ELSŐ sor maga a szerver (a fordított zóna is ebből készül)
$GEPEK='ceg-srv:192.168.50.1
nyomtato:192.168.50.50
posta:192.168.50.60'
$TOVABBITO='8.8.8.8 1.1.1.1'                  # innen tudja a külső neveket (több is lehet szóközzel: '8.8.8.8 1.1.1.1')
$CNAMEK='www:ceg-srv
intranet:ceg-srv'                    # ha alias (CNAME) kell - alias:melyik gépre mutat
$MX='10:posta'                       # ha levelezőszerver (MX) kell - prioritás:gépnév (a gép legyen a GEPEK között)
$IPV6='nyomtato:fd00:50::50'           # ha IPv6-os (AAAA) rekord kell - név:IPv6-cím
$MASIK_ZONA='intranet.local'         # ha MÁSODIK zóna (tartomány) is kell
$MASIK_GEPEK='portal:192.168.50.52
wiki:192.168.50.51'                  # - a második zóna rekordjai, soronként név:IP
$FELTETELES='partner.local:192.168.20.1'  # ha egy másik cég zónáját az ő DNS-szervere adja (feltételes továbbító) - zóna:DNS IP
$CSAK_EZEN='192.168.50.1'            # ha a DNS csak egy címen figyeljen (két kártyánál: a belső cím)
# ===== PARANCSOK - nem kell átírni =====
# [-] Telepítés (tartományvezérlőn már fent van) és a segédek
if (-not (Get-WindowsFeature DNS).Installed) { Install-WindowsFeature -Name DNS -IncludeManagementTools | Out-Null }
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
$DC = (Get-CimInstance Win32_ComputerSystem).DomainRole -ge 4                      # tartományvezérlő-e
function zona($Nev) {
    if (Get-DnsServerZone -Name $Nev -ErrorAction SilentlyContinue) { return }
    if ($DC) { Add-DnsServerPrimaryZone -Name $Nev -ReplicationScope Domain } else { Add-DnsServerPrimaryZone -Name $Nev -ZoneFile "$Nev.dns" }
}
function rekord($Zona, $Nev, $Tipus, $Par) {       # ha már van ilyen rekord, lecseréli
    Get-DnsServerResourceRecord -ZoneName $Zona -Name $Nev -RRType $Tipus -ErrorAction SilentlyContinue | Remove-DnsServerResourceRecord -ZoneName $Zona -Force
    & "Add-DnsServerResourceRecord$Tipus" -ZoneName $Zona -Name $Nev @Par
}
# [TARTOMANY GEPEK] Zóna, A rekordok, fordított zóna a PTR rekordokkal
function gepek($Zona, $Lista) {
    foreach ($s in sorok $Lista) {
        $n, $c = $s -split ':'; $o = $c -split '\.'; $r = "$($o[2]).$($o[1]).$($o[0]).in-addr.arpa"
        zona $r
        rekord $Zona $n 'A' @{ IPv4Address = $c }
        rekord $r $o[3] 'Ptr' @{ PtrDomainName = "$n.$Zona" }
    }
}
zona $TARTOMANY
gepek $TARTOMANY $GEPEK
# [TOVABBITO] Továbbítók
Set-DnsServerForwarder -IPAddress (-split $TOVABBITO)
# [CNAMEK] Aliasok
foreach ($s in sorok $CNAMEK) { $a, $g = $s -split ':'; rekord $TARTOMANY $a 'CName' @{ HostNameAlias = "$g.$TARTOMANY" } }
# [MX] Levelezőszerver
if ($MX) { $p, $g = $MX -split ':'; rekord $TARTOMANY '.' 'MX' @{ MailExchange = "$g.$TARTOMANY"; Preference = $p } }
# [IPV6] AAAA rekord
foreach ($s in sorok $IPV6) { $n, $c = $s -split ':', 2; rekord $TARTOMANY $n 'AAAA' @{ IPv6Address = $c } }
# [MASIK_ZONA MASIK_GEPEK] Második zóna a rekordjaival
if ($MASIK_ZONA) { zona $MASIK_ZONA; gepek $MASIK_ZONA $MASIK_GEPEK }
# [FELTETELES] Feltételes továbbító
foreach ($s in sorok $FELTETELES) {
    $z, $c = $s -split ':'
    if (-not (Get-DnsServerZone -Name $z -ErrorAction SilentlyContinue)) { Add-DnsServerConditionalForwarderZone -Name $z -MasterServers $c }
}
# [CSAK_EZEN] Csak ezen a címen figyel, és a szerver neve is csak erre mutat (két hálókártyánál a külső cím ne kerüljön a DNS-be)
if ($CSAK_EZEN) {
    Set-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Services\DNS\Parameters -Name PublishAddresses -Value $CSAK_EZEN
    $d = Get-DnsServerSetting -All -WarningAction SilentlyContinue; $d.ListeningIPAddress = @($CSAK_EZEN); Set-DnsServerSetting -InputObject $d -WarningAction SilentlyContinue
    Restart-Service DNS; Start-Sleep 3
    Get-DnsServerResourceRecord -ZoneName $TARTOMANY -Name $env:COMPUTERNAME -RRType A -ErrorAction SilentlyContinue | Where-Object { "$($_.RecordData.IPv4Address)" -ne $CSAK_EZEN } | Remove-DnsServerResourceRecord -ZoneName $TARTOMANY -Force
}
# [-] Ellenőrzés
'== ELLENORZES =='
$SZ = if ($CSAK_EZEN) { $CSAK_EZEN } else { '127.0.0.1' }
Get-DnsServerZone | Where-Object { -not $_.IsAutoCreated } | Format-Table ZoneName, ZoneType, IsReverseLookupZone -AutoSize
foreach ($s in sorok $GEPEK) { $n, $c = $s -split ':'; "$n.$TARTOMANY -> " + (Resolve-DnsName "$n.$TARTOMANY" -Type A -Server $SZ -DnsOnly -ErrorAction SilentlyContinue).IPAddress; "$c -> " + (Resolve-DnsName $c -Server $SZ -ErrorAction SilentlyContinue).NameHost }
foreach ($s in sorok $CNAMEK) { $a = ($s -split ':')[0]; "$a.$TARTOMANY -> " + @(Resolve-DnsName "$a.$TARTOMANY" -Server $SZ -ErrorAction SilentlyContinue)[0].NameHost }
foreach ($s in sorok $MASIK_GEPEK) { $n = ($s -split ':')[0]; "$n.$MASIK_ZONA -> " + (Resolve-DnsName "$n.$MASIK_ZONA" -Type A -Server $SZ -ErrorAction SilentlyContinue).IPAddress }
"kulso nev: bme.hu -> " + (Resolve-DnsName bme.hu -Type A -Server $SZ -ErrorAction SilentlyContinue | Select-Object -First 1).IPAddress
'@
$SZKRIPT['s09_dhcp'] = @'
# 09_dhcp.ps1 - SZERVER: DHCP-hatókör, kizárás, foglalás, engedélyezés az AD-ben. Újra is futtatható.
# ===== VÁLTOZÓK =====
$HATOKOR='Iroda'                      # a hatókör neve
$HALO='192.168.50.0/24'               # melyik hálónak oszt címet (a szervernek ebben a hálóban fix címe van)
$CIMEK='192.168.50.100-192.168.50.200'  # a kiosztható címek: tól-ig
$ATJARO='192.168.50.1'              # ezt az átjárót kapják a kliensek (ha a szerver az útválasztó: a szerver belső címe)
$DNS='192.168.50.1'                   # ezt a DNS-t kapják (általában a szerver)
$KIZART='192.168.50.120-192.168.50.130 192.168.50.150'  # ha vannak kizárt címek - tól-ig vagy egy cím, szóközzel több is
$TARTOMANY='ceg.local'               # ha a kliensek tartománynevet is kapnak
$BERLET_ORA=8                        # ha meg van adva a bérleti idő - óra (8 nap = 192)
$FOGLALAS='nyomtato|00-15-5D-01-02-03|192.168.50.60'       # ha egy gépnek mindig ugyanaz a cím kell - név|MAC|IP (auto: a kliens már kapott címet, a MAC-et onnan veszi)
#$PARTNER='dc-02.ceg.local'           # ha két DHCP-szerver osztja a terhelést (failover) - a másik szerver neve
# ===== PARANCSOK - nem kell átírni =====
# [-] Telepítés és a segédek
if (-not (Get-WindowsFeature DHCP).Installed) { Install-WindowsFeature -Name DHCP -IncludeManagementTools | Out-Null }
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
# [HATOKOR HALO CIMEK] Hatókör; a maszk a / utáni számból (24 -> 255.255.255.0)
$ID, $p = $HALO -split '/'
$MASZK = (0..3 | ForEach-Object { $b = [math]::Max(0, [math]::Min(8, [int]$p - 8 * $_)); 256 - [math]::Pow(2, 8 - $b) }) -join '.'
$tol, $ig = $CIMEK -split '-'
if (-not (Get-DhcpServerv4Scope -ScopeId $ID -ErrorAction SilentlyContinue)) { Add-DhcpServerv4Scope -Name $HATOKOR -StartRange $tol -EndRange $ig -SubnetMask $MASZK -State Active }
# [ATJARO DNS] Beállítások a klienseknek
Set-DhcpServerv4OptionValue -ScopeId $ID -Router $ATJARO -DnsServer (-split $DNS) -Force
# [KIZART] Kizárt címek
foreach ($k in szavak $KIZART) {
    $a, $z = $k -split '-'; if (-not $z) { $z = $a }
    if (-not (Get-DhcpServerv4ExclusionRange -ScopeId $ID | Where-Object { "$($_.StartRange)" -eq $a })) { Add-DhcpServerv4ExclusionRange -ScopeId $ID -StartRange $a -EndRange $z }
}
# [TARTOMANY] Tartománynév
if ($TARTOMANY) { Set-DhcpServerv4OptionValue -ScopeId $ID -DnsDomain $TARTOMANY }
# [BERLET_ORA] Bérleti idő
if ($BERLET_ORA) { Set-DhcpServerv4Scope -ScopeId $ID -LeaseDuration (New-TimeSpan -Hours $BERLET_ORA) }
# [FOGLALAS] Foglalás: egy gép mindig ugyanazt a címet kapja (a kliens az újraindítása után veszi fel)
foreach ($s in sorok $FOGLALAS) {
    $n, $mac, $c = $s -split '\|' | ForEach-Object { $_.Trim() }
    if ($mac -eq 'auto') { $mac = (Get-DhcpServerv4Lease -ScopeId $ID | Where-Object HostName -like "$n*" | Select-Object -First 1).ClientId }
    if (-not $mac) { "HIBA: $n meg nem kapott cimet, igy a MAC-cime sem ismert. A berletek:"; Get-DhcpServerv4Lease -ScopeId $ID | Format-Table IPAddress, ClientId, HostName -AutoSize; continue }
    if (-not (Get-DhcpServerv4Reservation -ScopeId $ID | Where-Object { "$($_.IPAddress)" -eq $c })) { Add-DhcpServerv4Reservation -ScopeId $ID -IPAddress $c -ClientId $mac -Name $n }
}
# [-] Engedélyezés az AD-ben (csak tartományban kell)
if ((Get-CimInstance Win32_ComputerSystem).PartOfDomain) {
    $TELJES = "$env:COMPUTERNAME.$((Get-CimInstance Win32_ComputerSystem).Domain)"
    $elo = ($ID -split '\.')[0..2] -join '.'; $SAJAT = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -like "$elo.*" | Select-Object -First 1).IPAddress
    if (-not (Get-DhcpServerInDC | Where-Object DnsName -eq $TELJES)) { Add-DhcpServerInDC -DnsName $TELJES -IPAddress $SAJAT }
    Add-DhcpServerSecurityGroup
}
Restart-Service DHCPServer
# [PARTNER] Feladatátvétel: 50-50 % (a partneren előbb: DHCP telepítve és engedélyezve, hatókör nélkül)
if ($PARTNER) { Add-DhcpServerv4Failover -Name 'DHCP-Failover' -PartnerServer $PARTNER -ScopeId $ID -LoadBalancePercent 50 -SharedSecret 'Failover2026!' -Force }
# [-] Ellenőrzés
'== ELLENORZES =='
Get-DhcpServerv4Scope -ScopeId $ID | Format-Table Name, ScopeId, SubnetMask, StartRange, EndRange, LeaseDuration, State -AutoSize
Get-DhcpServerv4OptionValue -ScopeId $ID | Format-Table OptionId, Name, Value -AutoSize
Get-DhcpServerv4ExclusionRange -ScopeId $ID | Format-Table StartRange, EndRange -AutoSize
Get-DhcpServerv4Reservation -ScopeId $ID | Format-Table IPAddress, ClientId, Name -AutoSize
Get-DhcpServerv4Lease -ScopeId $ID | Format-Table IPAddress, HostName, ClientId, AddressState -AutoSize
Get-DhcpServerInDC -ErrorAction SilentlyContinue | Format-Table DnsName, IPAddress -AutoSize
'@
$SZKRIPT['s09_dhcp_auto'] = @'
# 09_dhcp.ps1 - SZERVER: DHCP-hatókör, kizárás, foglalás, engedélyezés az AD-ben. Újra is futtatható.
# ===== VÁLTOZÓK =====
$HATOKOR='Iroda'                      # a hatókör neve
$HALO='192.168.50.0/24'               # melyik hálónak oszt címet (a szervernek ebben a hálóban fix címe van)
$CIMEK='192.168.50.100-192.168.50.200'  # a kiosztható címek: tól-ig
$ATJARO='192.168.50.1'              # ezt az átjárót kapják a kliensek (ha a szerver az útválasztó: a szerver belső címe)
$DNS='192.168.50.1'                   # ezt a DNS-t kapják (általában a szerver)
#$KIZART='192.168.50.120-192.168.50.130 192.168.50.150'  # ha vannak kizárt címek - tól-ig vagy egy cím, szóközzel több is
#$TARTOMANY='ceg.local'               # ha a kliensek tartománynevet is kapnak
#$BERLET_ORA=8                        # ha meg van adva a bérleti idő - óra (8 nap = 192)
$FOGLALAS='KLIENS-01|auto|192.168.50.111'       # ha egy gépnek mindig ugyanaz a cím kell - név|MAC|IP (auto: a kliens már kapott címet, a MAC-et onnan veszi)
#$PARTNER='dc-02.ceg.local'           # ha két DHCP-szerver osztja a terhelést (failover) - a másik szerver neve
# ===== PARANCSOK - nem kell átírni =====
# [-] Telepítés és a segédek
if (-not (Get-WindowsFeature DHCP).Installed) { Install-WindowsFeature -Name DHCP -IncludeManagementTools | Out-Null }
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
# [HATOKOR HALO CIMEK] Hatókör; a maszk a / utáni számból (24 -> 255.255.255.0)
$ID, $p = $HALO -split '/'
$MASZK = (0..3 | ForEach-Object { $b = [math]::Max(0, [math]::Min(8, [int]$p - 8 * $_)); 256 - [math]::Pow(2, 8 - $b) }) -join '.'
$tol, $ig = $CIMEK -split '-'
if (-not (Get-DhcpServerv4Scope -ScopeId $ID -ErrorAction SilentlyContinue)) { Add-DhcpServerv4Scope -Name $HATOKOR -StartRange $tol -EndRange $ig -SubnetMask $MASZK -State Active }
# [ATJARO DNS] Beállítások a klienseknek
Set-DhcpServerv4OptionValue -ScopeId $ID -Router $ATJARO -DnsServer (-split $DNS) -Force
# [KIZART] Kizárt címek
foreach ($k in szavak $KIZART) {
    $a, $z = $k -split '-'; if (-not $z) { $z = $a }
    if (-not (Get-DhcpServerv4ExclusionRange -ScopeId $ID | Where-Object { "$($_.StartRange)" -eq $a })) { Add-DhcpServerv4ExclusionRange -ScopeId $ID -StartRange $a -EndRange $z }
}
# [TARTOMANY] Tartománynév
if ($TARTOMANY) { Set-DhcpServerv4OptionValue -ScopeId $ID -DnsDomain $TARTOMANY }
# [BERLET_ORA] Bérleti idő
if ($BERLET_ORA) { Set-DhcpServerv4Scope -ScopeId $ID -LeaseDuration (New-TimeSpan -Hours $BERLET_ORA) }
# [FOGLALAS] Foglalás: egy gép mindig ugyanazt a címet kapja (a kliens az újraindítása után veszi fel)
foreach ($s in sorok $FOGLALAS) {
    $n, $mac, $c = $s -split '\|' | ForEach-Object { $_.Trim() }
    if ($mac -eq 'auto') { $mac = (Get-DhcpServerv4Lease -ScopeId $ID | Where-Object HostName -like "$n*" | Select-Object -First 1).ClientId }
    if (-not $mac) { "HIBA: $n meg nem kapott cimet, igy a MAC-cime sem ismert. A berletek:"; Get-DhcpServerv4Lease -ScopeId $ID | Format-Table IPAddress, ClientId, HostName -AutoSize; continue }
    if (-not (Get-DhcpServerv4Reservation -ScopeId $ID | Where-Object { "$($_.IPAddress)" -eq $c })) { Add-DhcpServerv4Reservation -ScopeId $ID -IPAddress $c -ClientId $mac -Name $n }
}
# [-] Engedélyezés az AD-ben (csak tartományban kell)
if ((Get-CimInstance Win32_ComputerSystem).PartOfDomain) {
    $TELJES = "$env:COMPUTERNAME.$((Get-CimInstance Win32_ComputerSystem).Domain)"
    $elo = ($ID -split '\.')[0..2] -join '.'; $SAJAT = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -like "$elo.*" | Select-Object -First 1).IPAddress
    if (-not (Get-DhcpServerInDC | Where-Object DnsName -eq $TELJES)) { Add-DhcpServerInDC -DnsName $TELJES -IPAddress $SAJAT }
    Add-DhcpServerSecurityGroup
}
Restart-Service DHCPServer
# [PARTNER] Feladatátvétel: 50-50 % (a partneren előbb: DHCP telepítve és engedélyezve, hatókör nélkül)
if ($PARTNER) { Add-DhcpServerv4Failover -Name 'DHCP-Failover' -PartnerServer $PARTNER -ScopeId $ID -LoadBalancePercent 50 -SharedSecret 'Failover2026!' -Force }
# [-] Ellenőrzés
'== ELLENORZES =='
Get-DhcpServerv4Scope -ScopeId $ID | Format-Table Name, ScopeId, SubnetMask, StartRange, EndRange, LeaseDuration, State -AutoSize
Get-DhcpServerv4OptionValue -ScopeId $ID | Format-Table OptionId, Name, Value -AutoSize
Get-DhcpServerv4ExclusionRange -ScopeId $ID | Format-Table StartRange, EndRange -AutoSize
Get-DhcpServerv4Reservation -ScopeId $ID | Format-Table IPAddress, ClientId, Name -AutoSize
Get-DhcpServerv4Lease -ScopeId $ID | Format-Table IPAddress, HostName, ClientId, AddressState -AutoSize
Get-DhcpServerInDC -ErrorAction SilentlyContinue | Format-Table DnsName, IPAddress -AutoSize
'@
$SZKRIPT['s10_nat'] = @'
# 10_nat.ps1 - SZERVER: útválasztó NAT-tal (két kártya kell: 1. blokk, BELSO_IP). Újra is futtatható.
# ===== VÁLTOZÓK =====
$BELSO_HALO='192.168.50.0/24'          # innen mehet ki forgalom az internetre
$PORT_BEFELE='8081:192.168.50.10:80'  # ha kívülről el kell érni egy belső gépet - külső port:belső IP:belső port
#$RRAS='igen'                         # ha a feladat kifejezetten az "Útválasztás és távelérés" (RRAS) NAT-ját kéri
# ===== PARANCSOK - nem kell átírni =====
# [-] A két kártya: a külsőn van az alapértelmezett átjáró, a belsőnek a belső hálóban van címe
$KULSO = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Sort-Object RouteMetric | Select-Object -First 1).InterfaceAlias
$elo = ($BELSO_HALO -split '\.')[0..2] -join '.'
$BELSO = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -like "$elo.*" | Select-Object -First 1).InterfaceAlias
"Kulso kartya: $KULSO - belso kartya: $BELSO"
if (-not $KULSO -or -not $BELSO) { 'HIBA: ket kartya kell, a belson a belso halo egy cimevel (1. blokk, BELSO_IP)'; exit }
Install-WindowsFeature -Name Routing -IncludeManagementTools | Format-Table Success, ExitCode -AutoSize      # 5-15 perc is lehet, 24%-nál sokáig áll
# [-] Ha volt már ilyen beállítás, előbb törli: porttovábbítás, NAT, RRAS (ezért futtatható újra)
Get-NetNatStaticMapping -ErrorAction SilentlyContinue | Remove-NetNatStaticMapping -Confirm:$false
Get-NetNat -ErrorAction SilentlyContinue | Remove-NetNat -Confirm:$false
if ((Get-Service RemoteAccess -ErrorAction SilentlyContinue).Status -eq 'Running') { Uninstall-RemoteAccess -Force }
# [BELSO_HALO] NAT és csomagtovábbítás a két kártya között
if (-not $RRAS) {
    New-NetNat -Name 'BelsoNAT' -InternalIPInterfaceAddressPrefix $BELSO_HALO | Out-Null
    Set-NetIPInterface -InterfaceAlias $BELSO -Forwarding Enabled
    Set-NetIPInterface -InterfaceAlias $KULSO -Forwarding Enabled
}
# [RRAS] NAT az Útválasztás és távelérés szolgáltatással
if ($RRAS) {
    Install-RemoteAccess -VpnType RoutingOnly
    netsh routing ip nat install | Out-Null
    foreach ($k in $KULSO, $BELSO) { netsh routing ip nat delete interface name="$k" | Out-Null }      # a korábbi beállítás és porttovábbítás törlése
    netsh routing ip nat add interface name="$KULSO" mode=full | Out-Null
    netsh routing ip nat add interface name="$BELSO" mode=private | Out-Null
    Restart-Service RemoteAccess
}
# [PORT_BEFELE] Port továbbítása egy belső gépre
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
foreach ($s in szavak $PORT_BEFELE) {
    $kp, $bi, $bp = $s -split ':'
    if ($RRAS) { netsh routing ip nat add portmapping name="$KULSO" proto=tcp publicip=0.0.0.0 publicport=$kp privateip=$bi privateport=$bp }
    else { Add-NetNatStaticMapping -NatName 'BelsoNAT' -Protocol TCP -ExternalIPAddress '0.0.0.0/0' -ExternalPort $kp -InternalIPAddress $bi -InternalPort $bp | Out-Null }
}
# [-] Ellenőrzés
'== ELLENORZES =='
Get-NetNat -ErrorAction SilentlyContinue | Format-Table Name, InternalIPInterfaceAddressPrefix, Active -AutoSize
Get-NetNatStaticMapping -ErrorAction SilentlyContinue | Format-Table ExternalPort, InternalIPAddress, InternalPort -AutoSize
if ($RRAS) { netsh routing ip nat show interface; netsh routing dump | Select-String 'portmapping' }
Get-NetIPInterface -AddressFamily IPv4 | Where-Object InterfaceAlias -in $KULSO, $BELSO | Format-Table InterfaceAlias, Forwarding, Dhcp -AutoSize
'Proba a kliensrol: Test-NetConnection 8.8.8.8 -> PingSucceeded True'
'@
$SZKRIPT['s10_rras'] = @'
# 10_nat.ps1 - SZERVER: útválasztó NAT-tal (két kártya kell: 1. blokk, BELSO_IP). Újra is futtatható.
# ===== VÁLTOZÓK =====
$BELSO_HALO='192.168.50.0/24'          # innen mehet ki forgalom az internetre
$PORT_BEFELE='8081:192.168.50.10:80'  # ha kívülről el kell érni egy belső gépet - külső port:belső IP:belső port
$RRAS='igen'                         # ha a feladat kifejezetten az "Útválasztás és távelérés" (RRAS) NAT-ját kéri
# ===== PARANCSOK - nem kell átírni =====
# [-] A két kártya: a külsőn van az alapértelmezett átjáró, a belsőnek a belső hálóban van címe
$KULSO = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Sort-Object RouteMetric | Select-Object -First 1).InterfaceAlias
$elo = ($BELSO_HALO -split '\.')[0..2] -join '.'
$BELSO = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -like "$elo.*" | Select-Object -First 1).InterfaceAlias
"Kulso kartya: $KULSO - belso kartya: $BELSO"
if (-not $KULSO -or -not $BELSO) { 'HIBA: ket kartya kell, a belson a belso halo egy cimevel (1. blokk, BELSO_IP)'; exit }
Install-WindowsFeature -Name Routing -IncludeManagementTools | Format-Table Success, ExitCode -AutoSize      # 5-15 perc is lehet, 24%-nál sokáig áll
# [-] Ha volt már ilyen beállítás, előbb törli: porttovábbítás, NAT, RRAS (ezért futtatható újra)
Get-NetNatStaticMapping -ErrorAction SilentlyContinue | Remove-NetNatStaticMapping -Confirm:$false
Get-NetNat -ErrorAction SilentlyContinue | Remove-NetNat -Confirm:$false
if ((Get-Service RemoteAccess -ErrorAction SilentlyContinue).Status -eq 'Running') { Uninstall-RemoteAccess -Force }
# [BELSO_HALO] NAT és csomagtovábbítás a két kártya között
if (-not $RRAS) {
    New-NetNat -Name 'BelsoNAT' -InternalIPInterfaceAddressPrefix $BELSO_HALO | Out-Null
    Set-NetIPInterface -InterfaceAlias $BELSO -Forwarding Enabled
    Set-NetIPInterface -InterfaceAlias $KULSO -Forwarding Enabled
}
# [RRAS] NAT az Útválasztás és távelérés szolgáltatással
if ($RRAS) {
    Install-RemoteAccess -VpnType RoutingOnly
    netsh routing ip nat install | Out-Null
    foreach ($k in $KULSO, $BELSO) { netsh routing ip nat delete interface name="$k" | Out-Null }      # a korábbi beállítás és porttovábbítás törlése
    netsh routing ip nat add interface name="$KULSO" mode=full | Out-Null
    netsh routing ip nat add interface name="$BELSO" mode=private | Out-Null
    Restart-Service RemoteAccess
}
# [PORT_BEFELE] Port továbbítása egy belső gépre
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
foreach ($s in szavak $PORT_BEFELE) {
    $kp, $bi, $bp = $s -split ':'
    if ($RRAS) { netsh routing ip nat add portmapping name="$KULSO" proto=tcp publicip=0.0.0.0 publicport=$kp privateip=$bi privateport=$bp }
    else { Add-NetNatStaticMapping -NatName 'BelsoNAT' -Protocol TCP -ExternalIPAddress '0.0.0.0/0' -ExternalPort $kp -InternalIPAddress $bi -InternalPort $bp | Out-Null }
}
# [-] Ellenőrzés
'== ELLENORZES =='
Get-NetNat -ErrorAction SilentlyContinue | Format-Table Name, InternalIPInterfaceAddressPrefix, Active -AutoSize
Get-NetNatStaticMapping -ErrorAction SilentlyContinue | Format-Table ExternalPort, InternalIPAddress, InternalPort -AutoSize
if ($RRAS) { netsh routing ip nat show interface; netsh routing dump | Select-String 'portmapping' }
Get-NetIPInterface -AddressFamily IPv4 | Where-Object InterfaceAlias -in $KULSO, $BELSO | Format-Table InterfaceAlias, Forwarding, Dhcp -AutoSize
'Proba a kliensrol: Test-NetConnection 8.8.8.8 -> PingSucceeded True'
'@
$SZKRIPT['s11_web'] = @'
# 11_web.ps1 - SZERVER: IIS webszerver, több webhely név vagy port alapján, http és https. Újra is futtatható.
# ===== VÁLTOZÓK =====
# soronként egy webhely:  név | port | mappa | szöveg az oldalra     (https-hez a port: 443/https)
$OLDALAK='intranet.ceg.local | 80 | C:\inetpub\intranet | Üdvözöljük a cégnél!
www.ceg.local | 8080 | C:\inetpub\www | Nyilvános oldal
bolt.ceg.local | 443/https | C:\inetpub\bolt | Webshop'
$ALAPOLDAL_KI='igen'                 # ha az IIS gyári oldala ne fusson
$DNS_REKORD='igen'                   # ha a nevek még nincsenek a DNS-ben: alias (CNAME) erre a szerverre
$SZERKESZTOK='G_Informatika'                 # ha egy csoport tagjai szerkeszthetik az oldalakat - csoport
$CSAK_INNEN='192.168.50.0/24'        # ha az oldalak csak erről a hálóról érhetők el
# ===== PARANCSOK - nem kell átírni =====
# [-] Telepítés és a segéd
if (-not (Get-WindowsFeature Web-Server).Installed) { Install-WindowsFeature -Name Web-Server -IncludeManagementTools | Out-Null }
Import-Module WebAdministration
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
# [ALAPOLDAL_KI] A gyári oldal leállítása
if ($ALAPOLDAL_KI) { Stop-Website -Name 'Default Web Site'; Set-ItemProperty 'IIS:\Sites\Default Web Site' -Name serverAutoStart -Value $false }
# [OLDALAK] Webhelyek: mappa, oldal, kötés, tűzfal
foreach ($s in sorok $OLDALAK) {
    $nev, $port, $mappa, $szoveg = $s -split '\|' | ForEach-Object { $_.Trim() }
    $port, $prot = $port -split '/'; $ssl = $prot -eq 'https'
    New-Item -ItemType Directory -Path $mappa -Force | Out-Null
    if (-not (Test-Path "$mappa\index.html")) { "<!DOCTYPE html><html><head><meta charset=`"utf-8`"><title>$nev</title></head><body><h1>$szoveg</h1><p>$nev</p></body></html>" | Out-File "$mappa\index.html" -Encoding UTF8 }
    icacls $mappa /grant 'IIS_IUSRS:(OI)(CI)RX' 'IUSR:(OI)(CI)RX' | Out-Null
    if (Get-Website | Where-Object Name -eq "$nev-$port") { Remove-Website -Name "$nev-$port" }
    if ($ssl) {
        New-Website -Name "$nev-$port" -Port $port -HostHeader $nev -PhysicalPath $mappa -Ssl | Out-Null
        $cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -eq "CN=$nev" | Select-Object -First 1
        if (-not $cert) { $cert = New-SelfSignedCertificate -DnsName $nev, $env:COMPUTERNAME -CertStoreLocation Cert:\LocalMachine\My }
        (Get-WebBinding -Name "$nev-$port" -Protocol https).AddSslCertificate($cert.Thumbprint, 'My')
    } else { New-Website -Name "$nev-$port" -Port $port -HostHeader $nev -PhysicalPath $mappa | Out-Null }
    if (-not (Get-NetFirewallRule -DisplayName "Web $port" -ErrorAction SilentlyContinue)) { New-NetFirewallRule -DisplayName "Web $port" -Direction Inbound -Protocol TCP -LocalPort $port -Action Allow | Out-Null }
    # [DNS_REKORD]
    if ($DNS_REKORD) {
        $g, $z = $nev -split '\.', 2
        if (-not (Get-DnsServerResourceRecord -ZoneName $z -Name $g -ErrorAction SilentlyContinue)) { Add-DnsServerResourceRecordCName -ZoneName $z -Name $g -HostNameAlias "$env:COMPUTERNAME.$z" }
    }
    # [SZERKESZTOK]
    if ($SZERKESZTOK) { icacls $mappa /grant "${SZERKESZTOK}:(OI)(CI)M" | Out-Null }
    # [CSAK_INNEN]
    if ($CSAK_INNEN) { Set-NetFirewallRule -DisplayName "Web $port" -RemoteAddress $CSAK_INNEN; Get-NetFirewallRule -Name 'IIS-WebServerRole-*' -ErrorAction SilentlyContinue | Set-NetFirewallRule -RemoteAddress $CSAK_INNEN }
}
# [-] Ellenőrzés
'== ELLENORZES =='
Get-Website | Format-Table Name, State, PhysicalPath, @{n='Kotes'; e={$_.Bindings.Collection.bindingInformation -join ' '}} -AutoSize
foreach ($s in sorok $OLDALAK) {
    $nev, $port, $null = $s -split '\|' | ForEach-Object { $_.Trim() }; $port, $prot = $port -split '/'; if (-not $prot) { $prot = 'http' }
    "${prot}://${nev}:$port -> " + (curl.exe -sk -o NUL -w '%{http_code}' --resolve "${nev}:${port}:127.0.0.1" "${prot}://${nev}:$port/")      # 200 = jó
}
'@
$SZKRIPT['s12_ftp'] = @'
# 12_ftp.ps1 - SZERVER: FTP-kiszolgáló (IIS): csoportos és névtelen hozzáférés, SSL. Újra is futtatható.
# ===== VÁLTOZÓK =====
$CSOPORT='G_Informatika'                      # csak ennek a csoportnak a tagjai léphetnek be (írhatnak is) · mindenki: 'Domain Users' · nem kell ilyen: ''
$MAPPA='C:\FTP\web'                   # ebbe a mappába kerülnek belépés után
$PORT=21
$TITKOS='igen'                       # ha SSL-lel is el kell érni (önaláírt tanúsítvány)
$NEVTELEN='C:\FTP\pub'               # ha névtelen (anonymous) hozzáférés is kell, csak olvasásra - mappa
$NEVTELEN_PORT=2121                  # - a névtelen oldal portja (ne legyen ugyanaz, mint a fenti)
$NEVTELEN_FELTOLTES='Upload'         # - ha a névtelen egy almappába fel is tölthet - az almappa neve
# ===== PARANCSOK - nem kell átírni =====
# [-] Telepítés, passzív portok (enélkül a listázás nem működik), tűzfal
Install-WindowsFeature -Name Web-FTP-Server, Web-Mgmt-Console -IncludeManagementTools | Out-Null
Import-Module WebAdministration
Set-WebConfigurationProperty -PSPath 'IIS:\' -Filter 'system.ftpServer/firewallSupport' -Name 'lowDataChannelPort'  -Value 50000
Set-WebConfigurationProperty -PSPath 'IIS:\' -Filter 'system.ftpServer/firewallSupport' -Name 'highDataChannelPort' -Value 50100
if ($NEVTELEN -and -not $NEVTELEN_PORT) { $NEVTELEN_PORT = 2121 }
Get-NetFirewallRule -DisplayName 'FTP + passziv' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName 'FTP + passziv' -Direction Inbound -Protocol TCP -LocalPort @($PORT, $NEVTELEN_PORT, '50000-50100' | Where-Object { $_ }) -Action Allow | Out-Null
function oldal($Nev, $Port, $Ut) {                 # FTP-webhely létrehozása (ha már van ilyen nevű, lecseréli)
    New-Item -ItemType Directory -Path $Ut -Force | Out-Null
    if (Get-Website | Where-Object Name -eq $Nev) { Clear-WebConfiguration -Filter '/system.ftpServer/security/authorization' -PSPath 'IIS:\' -Location $Nev; Remove-Website -Name $Nev }
    New-WebFtpSite -Name $Nev -Port $Port -PhysicalPath $Ut | Out-Null
    Set-ItemProperty "IIS:\Sites\$Nev" -Name ftpServer.security.ssl.controlChannelPolicy -Value 'SslAllow'
    Set-ItemProperty "IIS:\Sites\$Nev" -Name ftpServer.security.ssl.dataChannelPolicy -Value 'SslAllow'
}
# [CSOPORT MAPPA PORT] A csoport oldala: felhasználónévvel, olvasás + írás (az FTP-szabály ÉS az NTFS-jog együtt engedi)
if ($CSOPORT) {
    oldal 'FTP-csoport' $PORT $MAPPA
    icacls $MAPPA /grant "${CSOPORT}:(OI)(CI)M" | Out-Null
    Set-ItemProperty 'IIS:\Sites\FTP-csoport' -Name ftpServer.security.authentication.basicAuthentication.enabled -Value $true
    Add-WebConfiguration -Filter '/system.ftpServer/security/authorization' -PSPath 'IIS:\' -Location 'FTP-csoport' -Value @{accessType='Allow'; roles=$CSOPORT; permissions='Read,Write'}
}
# [TITKOS] Tanúsítvány a csoport oldalára
if ($TITKOS) {
    $cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -eq "CN=$env:COMPUTERNAME" | Select-Object -First 1
    if (-not $cert) { $cert = New-SelfSignedCertificate -DnsName $env:COMPUTERNAME -CertStoreLocation Cert:\LocalMachine\My }
    Set-ItemProperty 'IIS:\Sites\FTP-csoport' -Name ftpServer.security.ssl.serverCertHash -Value $cert.Thumbprint
}
# [NEVTELEN NEVTELEN_PORT NEVTELEN_FELTOLTES] Névtelen oldal: olvasás, feltölteni csak az almappába lehet
if ($NEVTELEN) {
    oldal 'FTP-nevtelen' $NEVTELEN_PORT $NEVTELEN
    'nevtelen proba' | Out-File "$NEVTELEN\olvassel.txt"
    icacls $NEVTELEN /grant 'IUSR:(OI)(CI)RX' | Out-Null
    Set-ItemProperty 'IIS:\Sites\FTP-nevtelen' -Name ftpServer.security.authentication.anonymousAuthentication.enabled -Value $true
    Add-WebConfiguration -Filter '/system.ftpServer/security/authorization' -PSPath 'IIS:\' -Location 'FTP-nevtelen' -Value @{accessType='Allow'; users='?'; permissions='Read'}
    if ($NEVTELEN_FELTOLTES) {
        New-Item -ItemType Directory -Path "$NEVTELEN\$NEVTELEN_FELTOLTES" -Force | Out-Null
        icacls "$NEVTELEN\$NEVTELEN_FELTOLTES" /grant 'IUSR:(OI)(CI)M' | Out-Null
        Add-WebConfiguration -Filter '/system.ftpServer/security/authorization' -PSPath 'IIS:\' -Location "FTP-nevtelen/$NEVTELEN_FELTOLTES" -Value @{accessType='Allow'; users='?'; permissions='Read,Write'}
    }
}
Restart-Service ftpsvc
# [-] Ellenőrzés
'== ELLENORZES =='
Get-Website | Where-Object Name -like 'FTP-*' | Format-Table Name, State, PhysicalPath, @{n='Kotes'; e={$_.Bindings.Collection.bindingInformation -join ' '}} -AutoSize
if ($NEVTELEN) { 'nevtelen lista:'; curl.exe -sS --list-only "ftp://localhost:$NEVTELEN_PORT/" }
'@
$SZKRIPT['s13_ido'] = @'
# 13_ido.ps1 - SZERVER vagy KLIENS: időszerver (NTP). Újra is futtatható.
# ===== VÁLTOZÓK =====
# az egyik sort kapcsold be: szerveren a KISZOLGAL-t, kliensen a FORRAS-t (tartományban a kliens magától a szervertől veszi az időt)
$KISZOLGAL='192.168.50.0/24'         # ha EZ a gép az időszerver - ez a háló kérdezheti
$KULSO_FORRAS='hu.pool.ntp.org'      # - ha az időszerver az internetről szinkronizáljon
#$FORRAS='192.168.50.1'               # ha EZ a gép kliens - ettől a szervertől veszi az időt
# ===== PARANCSOK - nem kell átírni =====
Set-Service w32time -StartupType Automatic; Start-Service w32time
# [KISZOLGAL KULSO_FORRAS] Időszerver, tűzfal: 123/udp
if ($KISZOLGAL) {
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpServer' -Name Enabled -Value 1
    if ($KULSO_FORRAS) { w32tm /config "/manualpeerlist:$KULSO_FORRAS,0x8" /syncfromflags:manual /reliable:yes /update }
    if (-not $KULSO_FORRAS) { w32tm /config /reliable:yes /update }
    if (-not (Get-NetFirewallRule -DisplayName 'NTP' -ErrorAction SilentlyContinue)) { New-NetFirewallRule -DisplayName 'NTP' -Direction Inbound -Protocol UDP -LocalPort 123 -RemoteAddress $KISZOLGAL -Action Allow | Out-Null }
}
# [FORRAS] Kliens
if ($FORRAS) { w32tm /config "/manualpeerlist:$FORRAS,0x8" /syncfromflags:manual /update }
# [-] Virtuális gépben a gazdagép ideje ne nyomja el a megadott forrást; újraindítás, szinkronizálás
$VMIC = 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\VMICTimeProvider'
if (($KULSO_FORRAS -or $FORRAS) -and (Test-Path $VMIC)) { Set-ItemProperty $VMIC -Name Enabled -Value 0 }
Restart-Service w32time
foreach ($i in 1..6) { Start-Sleep 5; $ki = w32tm /resync /force; if ("$ki" -match 'success') { break } }
$ki
# [-] Ellenőrzés
'== ELLENORZES =='
w32tm /query /source
w32tm /query /status
'@
$SZKRIPT['s14_tavoli'] = @'
# 14_tavoli_eleres.ps1 - SZERVER (vagy KLIENS): távoli asztal (RDP), PowerShell-távelérés (WinRM), SSH. Újra is futtatható.
# ===== VÁLTOZÓK =====
$RDP='igen'                          # ha távoli asztal kell
$RDP_KIK='G_Informatika'                      # - ha a rendszergazdákon kívül mások is beléphetnek távoli asztalon - csoport vagy felhasználó
$WINRM='igen'                        # ha a szervert távolról PowerShellből kell kezelni (Invoke-Command, Enter-PSSession)
$SSH='igen'                          # ha SSH-n is el kell érni a gépet
$CSAK_INNEN='192.168.50.0/24'        # ha a távoli elérés csak erről a hálóról engedélyezett
# ===== PARANCSOK - nem kell átírni =====
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
# [RDP RDP_KIK] Távoli asztal: bekapcsolás, tűzfal, jogosultak
if ($RDP) {
    Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
    Enable-NetFirewallRule -DisplayGroup 'Remote Desktop'
    if ($RDP_KIK) {
        $dc = (Get-CimInstance Win32_ComputerSystem).DomainRole -ge 4
        foreach ($k in szavak $RDP_KIK) { if ($dc) { Add-ADGroupMember -Identity 'Remote Desktop Users' -Members $k } else { Add-LocalGroupMember -Group 'Remote Desktop Users' -Member $k -ErrorAction SilentlyContinue } }
    }
}
# [WINRM] PowerShell-távelérés
if ($WINRM) { Enable-PSRemoting -Force -SkipNetworkProfileCheck | Out-Null; Enable-NetFirewallRule -DisplayGroup 'Windows Remote Management' }
# [SSH] OpenSSH-kiszolgáló
if ($SSH) {
    if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) { Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0 | Out-Null }
    Set-Service sshd -StartupType Automatic; Start-Service sshd
    if (-not (Get-NetFirewallRule -DisplayName 'SSH 22' -ErrorAction SilentlyContinue)) { New-NetFirewallRule -DisplayName 'SSH 22' -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow | Out-Null }
}
# [CSAK_INNEN] Csak a megadott hálóról
if ($CSAK_INNEN) {
    if ($RDP) { Set-NetFirewallRule -DisplayGroup 'Remote Desktop' -RemoteAddress $CSAK_INNEN }
    if ($WINRM) { Set-NetFirewallRule -DisplayGroup 'Windows Remote Management' -RemoteAddress $CSAK_INNEN }
    if ($SSH) { Set-NetFirewallRule -DisplayName 'SSH 22' -RemoteAddress $CSAK_INNEN; Get-NetFirewallRule -Name 'OpenSSH-Server*' -ErrorAction SilentlyContinue | Set-NetFirewallRule -RemoteAddress $CSAK_INNEN }
}
# [-] Ellenőrzés: ezeken a portokon figyel (3389 = RDP · 5985 = WinRM · 22 = SSH)
'== ELLENORZES =='
Get-NetTCPConnection -State Listen -LocalPort 3389, 5985, 22 -ErrorAction SilentlyContinue | Sort-Object LocalPort -Unique | Format-Table LocalPort, State -AutoSize
Get-Service TermService, WinRM, sshd -ErrorAction SilentlyContinue | Format-Table Name, Status, StartType -AutoSize
'@
$SZKRIPT['s15_tuzfal'] = @'
# 15_tuzfal.ps1 - SZERVER vagy KLIENS: tűzfalszabályok. Újra is futtatható.
# ===== VÁLTOZÓK =====
# soronként egy engedély:  port/protokoll | honnan     ('honnan' nélkül: bárhonnan) · több port: 800,8443/tcp · tartomány: 50000-50100/tcp
$ENGEDELY='8080/tcp | 192.168.50.0/24
3306/tcp | 192.168.50.0/24'
$BE='igen'                           # ha a tűzfalat mindhárom profilon be kell kapcsolni
#$KI='igen'                           # ha a feladat szerint a tűzfal legyen teljesen kikapcsolva
$BEJOVO_TILTVA='Public'              # ha egy profilon minden bejövő kapcsolat tiltva legyen - Public, Private vagy Domain
$PING_CSAK='192.168.50.0/24'         # ha pingelni csak erről a hálóról lehet
#$PING_TILTAS='igen'                  # ha a gép senkinek ne válaszoljon pingre
$KIFELE_TILTVA='25/tcp 23/tcp'       # ha a gépről KIFELÉ tiltani kell portokat
# ===== PARANCSOK - nem kell átírni =====
# [-] A szabályok neve "Vizsga ..." - minden futás ezeket törli, és elölről építi fel
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
Get-NetFirewallRule -DisplayName 'Vizsga *' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
# [BE] Tűzfal bekapcsolása
if ($BE) { Set-NetFirewallProfile -Profile Domain, Private, Public -Enabled True }
# [KI] Tűzfal kikapcsolása
if ($KI) { Set-NetFirewallProfile -Profile Domain, Private, Public -Enabled False }
# [ENGEDELY] Engedélyezett portok
foreach ($s in sorok $ENGEDELY) {
    $p, $h = $s -split '\|' | ForEach-Object { $_.Trim() }; $port, $prot = $p -split '/'
    $x = @{}; if ($h) { $x.RemoteAddress = $h }
    New-NetFirewallRule -DisplayName "Vizsga be $p" -Direction Inbound -Protocol $prot -LocalPort ($port -split ',') -Action Allow @x | Out-Null
    # ha ezt a portot egy másik szabály (webszerver, megosztás) már megnyitotta, az is csak innen engedjen
    if ($h) {
        Get-NetFirewallPortFilter -Protocol $prot.ToUpper() | Where-Object { $_.LocalPort -in ($port -split ',') } | Get-NetFirewallRule |
            Where-Object { $_.Direction -eq 'Inbound' -and $_.Action -eq 'Allow' } | Set-NetFirewallRule -RemoteAddress $h
    }
}
# [BEJOVO_TILTVA] Minden bejövő tiltva egy profilon
if ($BEJOVO_TILTVA) { Set-NetFirewallProfile -Profile $BEJOVO_TILTVA -DefaultInboundAction Block -Enabled True }
# [PING_CSAK] Ping csak a helyi hálózatból: a gyári ping-szabályok ki (a tartományvezérlőé is), helyettük egy saját
if ($PING_CSAK) {
    Get-NetFirewallPortFilter -Protocol ICMPv4 | Where-Object { "$($_.IcmpType)" -match '^(8|Any)' } | Get-NetFirewallRule |
        Where-Object { $_.Direction -eq 'Inbound' -and $_.Enabled -eq 'True' } | Disable-NetFirewallRule
    New-NetFirewallRule -DisplayName 'Vizsga ping a helyi halozatbol' -Direction Inbound -Protocol ICMPv4 -IcmpType 8 -RemoteAddress $PING_CSAK -Action Allow | Out-Null
}
# [PING_TILTAS] Ping tiltása
if ($PING_TILTAS) { New-NetFirewallRule -DisplayName 'Vizsga ping tiltva' -Direction Inbound -Protocol ICMPv4 -IcmpType 8 -Action Block | Out-Null }
# [KIFELE_TILTVA] Kimenő portok tiltása
foreach ($s in szavak $KIFELE_TILTVA) { $port, $prot = $s -split '/'; New-NetFirewallRule -DisplayName "Vizsga ki $s" -Direction Outbound -Protocol $prot -RemotePort $port -Action Block | Out-Null }
# [-] Ellenőrzés
'== ELLENORZES =='
Get-NetFirewallProfile | Format-Table Name, Enabled, DefaultInboundAction -AutoSize
Get-NetFirewallRule -DisplayName 'Vizsga *' -ErrorAction SilentlyContinue | Format-Table DisplayName, Direction, Action, @{n='Port'; e={($_ | Get-NetFirewallPortFilter).LocalPort}}, @{n='Honnan'; e={($_ | Get-NetFirewallAddressFilter).RemoteAddress}} -AutoSize
'@
$SZKRIPT['s16_mentes'] = @'
# 16_mentes.ps1 - SZERVER: mentés a Windows Server Backup-pal. Minden futás új mentést készít.
# ===== VÁLTOZÓK =====
$FORRAS='F:\Ceg'                      # mit ment (több mappa vesszővel)
$CEL='G'                              # melyik meghajtóra - betű (külön lemezhez előbb a 4. blokk)
$IDOZITES='21:30'                    # ha minden nap magától is fusson - óra:perc (több időpont vesszővel)
#$RENDSZER='igen'                     # ha a rendszerállapotot (System State, benne az AD) is menteni kell
# ===== PARANCSOK - nem kell átírni =====
# [-] Telepítés
if (-not (Get-WindowsFeature Windows-Server-Backup).Installed) { Install-WindowsFeature -Name Windows-Server-Backup -IncludeManagementTools | Out-Null }
# [FORRAS CEL] Mentési terv: mit és hová
$TERV = New-WBPolicy
foreach ($f in $FORRAS -split ',') { Add-WBFileSpec -Policy $TERV -FileSpec (New-WBFileSpec -FileSpec $f.Trim()) | Out-Null }
Add-WBBackupTarget -Policy $TERV -Target (New-WBBackupTarget -VolumePath "${CEL}:") | Out-Null
# [RENDSZER] Rendszerállapot
if ($RENDSZER) { Add-WBSystemState -Policy $TERV }
# [-] Mentés most
Start-WBBackup -Policy $TERV
# [IDOZITES] Napi időzítés
if ($IDOZITES) { Set-WBSchedule -Policy $TERV -Schedule ($IDOZITES -split ',' | ForEach-Object { [datetime]$_.Trim() }) | Out-Null; Set-WBPolicy -Policy $TERV -Force }
# [-] Ellenőrzés
'== ELLENORZES =='
Get-WBSummary | Format-List LastSuccessfulBackupTime, LastBackupResultHR, NextBackupTime, NumberOfVersions
Get-WBJob -Previous 1 | Format-List JobState, StartTime, EndTime, HResult, ErrorDescription
Get-ChildItem "${CEL}:\WindowsImageBackup" -ErrorAction SilentlyContinue | Format-Table Name, LastWriteTime -AutoSize
'@
$SZKRIPT['s16b_tomorites'] = @'
# 16b_tomorites.ps1 - SZERVER vagy KLIENS: tömörítés (zip) dátummal, kicsomagolás, időzítés. Újra is futtatható.
# ===== VÁLTOZÓK =====
$MIT='F:\Ceg\Kozos, F:\Ceg\HR'                         # mit tömörítsen - mappa vagy fájl (több is vesszővel)
$HOVA='G:\Zip'                     # ebbe a mappába kerül a zip, a neve: Ceg_2027-03-13.zip
$NEV='ceg'                    # ha a feladat megadja a zip nevét - név (a dátum magától mögé kerül)
#$DATUM_NELKUL='igen'                 # ha a zip nevében NE legyen dátum
$CSAK_EZEK='txt'             # ha csak bizonyos fájltípusok kellenek bele - kiterjesztések szóközzel
$LINK='legutobbi.zip'                # ha egy link mindig a legfrissebb zipre mutasson - a link neve
$MEGTART_NAP=14                      # ha a régi zipeket törölni kell - ennyi napnál régebbieket
$KICSOMAGOL='C:\Vissza'              # ha ki is kell csomagolni - mappa
$IDOZITES='18:00'                    # ha minden nap magától is fusson - óra:perc
# ===== PARANCSOK - nem kell átírni =====
# [MIT] Mit tömörítünk
$MIBOL = $MIT -split '\s*,\s*'
# [CSAK_EZEK] Csak a megadott fájltípusok, az almappákból is: válogatott másolat készül róluk
if ($CSAK_EZEK) {
    $T = "$env:TEMP\valogatott"; Remove-Item $T -Recurse -Force -ErrorAction SilentlyContinue
    $MIBOL = @(foreach ($m in $MIBOL) { $c = "$T\$(Split-Path $m -Leaf)"; robocopy $m $c ($CSAK_EZEK -split '\s+' | ForEach-Object { "*.$_" }) /S /NJH /NJS /NFL /NDL /NP | Out-Null; $c })
}
# [NEV DATUM_NELKUL] A zip neve: a mappa neve (vagy a megadott név) és a mai dátum
$ZNEV = (Split-Path $MIBOL[0] -Leaf) -replace '\.\w+$'
if ($NEV) { $ZNEV = $NEV }
$F = "$HOVA\${ZNEV}_$(Get-Date -Format 'yyyy-MM-dd').zip"
if ($DATUM_NELKUL) { $F = "$HOVA\$ZNEV.zip" }
# [HOVA] Tömörítés; az azonos nevűt felülírja
New-Item -ItemType Directory -Path $HOVA -Force | Out-Null
Compress-Archive -Path $MIBOL -DestinationPath $F -Force
# [LINK] A link mindig a legfrissebb zipre mutat
if ($LINK) { Remove-Item "$HOVA\$LINK" -Force -ErrorAction SilentlyContinue; New-Item -ItemType SymbolicLink -Path "$HOVA\$LINK" -Target $F | Out-Null }
# [MEGTART_NAP] A régi zipek törlése
if ($MEGTART_NAP) { Get-ChildItem $HOVA -Filter *.zip | Where-Object LastWriteTime -lt (Get-Date).AddDays(-$MEGTART_NAP) | Remove-Item -Force }
# [KICSOMAGOL] Kicsomagolás
if ($KICSOMAGOL) { Expand-Archive -Path $F -DestinationPath $KICSOMAGOL -Force }
# [IDOZITES] Minden nap magától is: az ütemező ennek a szkriptnek a másolatát futtatja, a SYSTEM nevében
if ($IDOZITES -and $PSCommandPath -notlike 'C:\Szkriptek\*') {
    $SZKRIPT = 'C:\Szkriptek\tomorites.ps1'
    New-Item -ItemType Directory -Path C:\Szkriptek -Force | Out-Null
    Copy-Item $PSCommandPath $SZKRIPT -Force
    $FUTTAT = New-ScheduledTaskAction -Execute 'PowerShell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File $SZKRIPT"
    $KI = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName 'Tomorites' -Action $FUTTAT -Trigger (New-ScheduledTaskTrigger -Daily -At $IDOZITES) -Principal $KI -Force | Out-Null
}
# [-] Ellenőrzés: a zipek, és a tartalom kicsomagolás nélkül
'== ELLENORZES =='
Get-ChildItem $HOVA -Filter *.zip | Format-Table Name, Length, LastWriteTime -AutoSize
Add-Type -AssemblyName System.IO.Compression.FileSystem
$Z = [IO.Compression.ZipFile]::OpenRead($F); $Z.Entries | Select-Object -First 15 FullName, Length | Format-Table -AutoSize; "A zipben: $($Z.Entries.Count) elem"; $Z.Dispose()
if ($KICSOMAGOL) { "Kicsomagolva: $(@(Get-ChildItem $KICSOMAGOL -Recurse -File).Count) fajl" }
if ($IDOZITES) { Get-ScheduledTaskInfo -TaskName 'Tomorites' | Format-List TaskName, NextRunTime }
'@
$SZKRIPT['s16b_alap'] = @'
# 16b_tomorites.ps1 - SZERVER vagy KLIENS: tömörítés (zip) dátummal, kicsomagolás, időzítés. Újra is futtatható.
# ===== VÁLTOZÓK =====
$MIT='F:\Ceg\Kozos'                         # mit tömörítsen - mappa vagy fájl (több is vesszővel)
$HOVA='G:\Zip'                     # ebbe a mappába kerül a zip, a neve: Ceg_2027-03-13.zip
#$NEV='ceg_mentes'                    # ha a feladat megadja a zip nevét - név (a dátum magától mögé kerül)
#$DATUM_NELKUL='igen'                 # ha a zip nevében NE legyen dátum
#$CSAK_EZEK='txt log csv'             # ha csak bizonyos fájltípusok kellenek bele - kiterjesztések szóközzel
#$LINK='legutobbi.zip'                # ha egy link mindig a legfrissebb zipre mutasson - a link neve
#$MEGTART_NAP=14                      # ha a régi zipeket törölni kell - ennyi napnál régebbieket
#$KICSOMAGOL='C:\Vissza'              # ha ki is kell csomagolni - mappa
#$IDOZITES='18:00'                    # ha minden nap magától is fusson - óra:perc
# ===== PARANCSOK - nem kell átírni =====
# [MIT] Mit tömörítünk
$MIBOL = $MIT -split '\s*,\s*'
# [CSAK_EZEK] Csak a megadott fájltípusok, az almappákból is: válogatott másolat készül róluk
if ($CSAK_EZEK) {
    $T = "$env:TEMP\valogatott"; Remove-Item $T -Recurse -Force -ErrorAction SilentlyContinue
    $MIBOL = @(foreach ($m in $MIBOL) { $c = "$T\$(Split-Path $m -Leaf)"; robocopy $m $c ($CSAK_EZEK -split '\s+' | ForEach-Object { "*.$_" }) /S /NJH /NJS /NFL /NDL /NP | Out-Null; $c })
}
# [NEV DATUM_NELKUL] A zip neve: a mappa neve (vagy a megadott név) és a mai dátum
$ZNEV = (Split-Path $MIBOL[0] -Leaf) -replace '\.\w+$'
if ($NEV) { $ZNEV = $NEV }
$F = "$HOVA\${ZNEV}_$(Get-Date -Format 'yyyy-MM-dd').zip"
if ($DATUM_NELKUL) { $F = "$HOVA\$ZNEV.zip" }
# [HOVA] Tömörítés; az azonos nevűt felülírja
New-Item -ItemType Directory -Path $HOVA -Force | Out-Null
Compress-Archive -Path $MIBOL -DestinationPath $F -Force
# [LINK] A link mindig a legfrissebb zipre mutat
if ($LINK) { Remove-Item "$HOVA\$LINK" -Force -ErrorAction SilentlyContinue; New-Item -ItemType SymbolicLink -Path "$HOVA\$LINK" -Target $F | Out-Null }
# [MEGTART_NAP] A régi zipek törlése
if ($MEGTART_NAP) { Get-ChildItem $HOVA -Filter *.zip | Where-Object LastWriteTime -lt (Get-Date).AddDays(-$MEGTART_NAP) | Remove-Item -Force }
# [KICSOMAGOL] Kicsomagolás
if ($KICSOMAGOL) { Expand-Archive -Path $F -DestinationPath $KICSOMAGOL -Force }
# [IDOZITES] Minden nap magától is: az ütemező ennek a szkriptnek a másolatát futtatja, a SYSTEM nevében
if ($IDOZITES -and $PSCommandPath -notlike 'C:\Szkriptek\*') {
    $SZKRIPT = 'C:\Szkriptek\tomorites.ps1'
    New-Item -ItemType Directory -Path C:\Szkriptek -Force | Out-Null
    Copy-Item $PSCommandPath $SZKRIPT -Force
    $FUTTAT = New-ScheduledTaskAction -Execute 'PowerShell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File $SZKRIPT"
    $KI = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName 'Tomorites' -Action $FUTTAT -Trigger (New-ScheduledTaskTrigger -Daily -At $IDOZITES) -Principal $KI -Force | Out-Null
}
# [-] Ellenőrzés: a zipek, és a tartalom kicsomagolás nélkül
'== ELLENORZES =='
Get-ChildItem $HOVA -Filter *.zip | Format-Table Name, Length, LastWriteTime -AutoSize
Add-Type -AssemblyName System.IO.Compression.FileSystem
$Z = [IO.Compression.ZipFile]::OpenRead($F); $Z.Entries | Select-Object -First 15 FullName, Length | Format-Table -AutoSize; "A zipben: $($Z.Entries.Count) elem"; $Z.Dispose()
if ($KICSOMAGOL) { "Kicsomagolva: $(@(Get-ChildItem $KICSOMAGOL -Recurse -File).Count) fajl" }
if ($IDOZITES) { Get-ScheduledTaskInfo -TaskName 'Tomorites' | Format-List TaskName, NextRunTime }
'@
$SZKRIPT['s16b_nelkul'] = @'
# 16b_tomorites.ps1 - SZERVER vagy KLIENS: tömörítés (zip) dátummal, kicsomagolás, időzítés. Újra is futtatható.
# ===== VÁLTOZÓK =====
$MIT='F:\Ceg\HR'                         # mit tömörítsen - mappa vagy fájl (több is vesszővel)
$HOVA='G:\Zip'                     # ebbe a mappába kerül a zip, a neve: Ceg_2027-03-13.zip
#$NEV='ceg_mentes'                    # ha a feladat megadja a zip nevét - név (a dátum magától mögé kerül)
$DATUM_NELKUL='igen'                 # ha a zip nevében NE legyen dátum
#$CSAK_EZEK='txt log csv'             # ha csak bizonyos fájltípusok kellenek bele - kiterjesztések szóközzel
#$LINK='legutobbi.zip'                # ha egy link mindig a legfrissebb zipre mutasson - a link neve
#$MEGTART_NAP=14                      # ha a régi zipeket törölni kell - ennyi napnál régebbieket
#$KICSOMAGOL='C:\Vissza'              # ha ki is kell csomagolni - mappa
#$IDOZITES='18:00'                    # ha minden nap magától is fusson - óra:perc
# ===== PARANCSOK - nem kell átírni =====
# [MIT] Mit tömörítünk
$MIBOL = $MIT -split '\s*,\s*'
# [CSAK_EZEK] Csak a megadott fájltípusok, az almappákból is: válogatott másolat készül róluk
if ($CSAK_EZEK) {
    $T = "$env:TEMP\valogatott"; Remove-Item $T -Recurse -Force -ErrorAction SilentlyContinue
    $MIBOL = @(foreach ($m in $MIBOL) { $c = "$T\$(Split-Path $m -Leaf)"; robocopy $m $c ($CSAK_EZEK -split '\s+' | ForEach-Object { "*.$_" }) /S /NJH /NJS /NFL /NDL /NP | Out-Null; $c })
}
# [NEV DATUM_NELKUL] A zip neve: a mappa neve (vagy a megadott név) és a mai dátum
$ZNEV = (Split-Path $MIBOL[0] -Leaf) -replace '\.\w+$'
if ($NEV) { $ZNEV = $NEV }
$F = "$HOVA\${ZNEV}_$(Get-Date -Format 'yyyy-MM-dd').zip"
if ($DATUM_NELKUL) { $F = "$HOVA\$ZNEV.zip" }
# [HOVA] Tömörítés; az azonos nevűt felülírja
New-Item -ItemType Directory -Path $HOVA -Force | Out-Null
Compress-Archive -Path $MIBOL -DestinationPath $F -Force
# [LINK] A link mindig a legfrissebb zipre mutat
if ($LINK) { Remove-Item "$HOVA\$LINK" -Force -ErrorAction SilentlyContinue; New-Item -ItemType SymbolicLink -Path "$HOVA\$LINK" -Target $F | Out-Null }
# [MEGTART_NAP] A régi zipek törlése
if ($MEGTART_NAP) { Get-ChildItem $HOVA -Filter *.zip | Where-Object LastWriteTime -lt (Get-Date).AddDays(-$MEGTART_NAP) | Remove-Item -Force }
# [KICSOMAGOL] Kicsomagolás
if ($KICSOMAGOL) { Expand-Archive -Path $F -DestinationPath $KICSOMAGOL -Force }
# [IDOZITES] Minden nap magától is: az ütemező ennek a szkriptnek a másolatát futtatja, a SYSTEM nevében
if ($IDOZITES -and $PSCommandPath -notlike 'C:\Szkriptek\*') {
    $SZKRIPT = 'C:\Szkriptek\tomorites.ps1'
    New-Item -ItemType Directory -Path C:\Szkriptek -Force | Out-Null
    Copy-Item $PSCommandPath $SZKRIPT -Force
    $FUTTAT = New-ScheduledTaskAction -Execute 'PowerShell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File $SZKRIPT"
    $KI = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName 'Tomorites' -Action $FUTTAT -Trigger (New-ScheduledTaskTrigger -Daily -At $IDOZITES) -Principal $KI -Force | Out-Null
}
# [-] Ellenőrzés: a zipek, és a tartalom kicsomagolás nélkül
'== ELLENORZES =='
Get-ChildItem $HOVA -Filter *.zip | Format-Table Name, Length, LastWriteTime -AutoSize
Add-Type -AssemblyName System.IO.Compression.FileSystem
$Z = [IO.Compression.ZipFile]::OpenRead($F); $Z.Entries | Select-Object -First 15 FullName, Length | Format-Table -AutoSize; "A zipben: $($Z.Entries.Count) elem"; $Z.Dispose()
if ($KICSOMAGOL) { "Kicsomagolva: $(@(Get-ChildItem $KICSOMAGOL -Recurse -File).Count) fajl" }
if ($IDOZITES) { Get-ScheduledTaskInfo -TaskName 'Tomorites' | Format-List TaskName, NextRunTime }
'@
$SZKRIPT['s16c_linkek'] = @'
# 16c_linkek.ps1 - SZERVER vagy KLIENS: hard link, szimbolikus link, parancsikon. Újra is futtatható.
# ===== VÁLTOZÓK =====
# soronként egy link:  meglévő fájl vagy mappa -> a link helye és neve
$HARDLINK='F:\Ceg\Kozos\szabaly.txt -> F:\Ceg\HR\szabaly.txt'  # ha hard link kell - csak fájlra, és csak ugyanazon a meghajtón
$SYMLINK='F:\Ceg\Kozos -> C:\Kozos
F:\Ceg\Kozos\szabaly.txt -> C:\Linkek\szabaly.txt'  # ha szimbolikus link kell - fájlra, mappára, másik meghajtóra is
$PARANCSIKON='F:\Ceg\Kozos -> C:\Users\Public\Desktop\Kozos.lnk'  # ha parancsikon kell (itt: mindenki asztalára) - a vége .lnk
# ===== PARANCSOK - nem kell átírni =====
# [-] Segédek: soronként egy pár; a hely előkészítése (a régi linket lecseréli, teli mappát nem töröl)
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function hely($Uj) {
    if (-not (Test-Path (Split-Path $Uj))) { New-Item -ItemType Directory -Path (Split-Path $Uj) -Force | Out-Null }
    if (Test-Path $Uj) { (Get-Item $Uj -Force).Delete() }
}
# [HARDLINK] Hard link: ugyanaz a fájl másik néven is. Ha az eredeti fájl nincs meg, létrehozza
foreach ($s in sorok $HARDLINK) {
    $r, $u = $s -split '\s*->\s*'
    if (-not (Test-Path $r)) { New-Item -ItemType File -Path $r -Force | Out-Null }
    hely $u
    New-Item -ItemType HardLink -Path $u -Target $r | Out-Null
}
# [SYMLINK] Szimbolikus link: csak mutató az eredetire
foreach ($s in sorok $SYMLINK) {
    $r, $u = $s -split '\s*->\s*'
    hely $u
    New-Item -ItemType SymbolicLink -Path $u -Target $r | Out-Null
}
# [PARANCSIKON] Parancsikon (.lnk)
foreach ($s in sorok $PARANCSIKON) {
    $r, $u = $s -split '\s*->\s*'
    $ikon = (New-Object -ComObject WScript.Shell).CreateShortcut($u); $ikon.TargetPath = $r; $ikon.Save()
}
# [-] Ellenőrzés: a hard linknél minden név, a szimbolikusnál a cél
'== ELLENORZES =='
foreach ($s in sorok $HARDLINK) { 'Ugyanaz a fajl ezeken a neveken:'; fsutil hardlink list ($s -split '\s*->\s*')[0] }
foreach ($s in sorok $SYMLINK) { Get-Item ($s -split '\s*->\s*')[1] | Format-Table FullName, LinkType, Target -AutoSize }
foreach ($s in sorok $PARANCSIKON) { Get-Item ($s -split '\s*->\s*')[1] | Format-Table FullName, Length -AutoSize }
'@
$SZKRIPT['s17_utemezes'] = @'
# 17_utemezes.ps1 - SZERVER: riport-szkript és ütemezett feladat. Újra is futtatható.
# ===== VÁLTOZÓK =====
$NEV='NapiRiport'                     # az ütemezett feladat neve
$KIMENET='C:\Riportok'                # ebbe a mappába kerül az eredmény
# mit csináljon - soronként egy parancs (amelyik nem kell, töröld ki a sorát; a $K a fenti mappa)
$PARANCSOK='Get-ADUser -Filter "Enabled -eq `$true" | Select-Object Name, SamAccountName | Export-Csv "$K\aktiv_felhasznalok.csv" -NoTypeInformation -Encoding UTF8
Get-Service | Where-Object { $_.StartType -eq "Automatic" -and $_.Status -eq "Stopped" } | Select-Object Name, DisplayName | Out-File "$K\leallt_szolgaltatasok.txt" -Encoding UTF8
Get-PSDrive -PSProvider FileSystem | Select-Object Name, @{n="SzabadGB"; e={[math]::Round($_.Free / 1GB, 2)}} | Out-File "$K\szabad_hely.txt" -Encoding UTF8
Get-Process | Sort-Object WorkingSet -Descending | Select-Object -First 10 Name, Id, WorkingSet | Out-File "$K\folyamatok.txt" -Encoding UTF8'
$IDO='07:00'                          # minden nap ekkor fut
$NAPOK='Monday, Friday'                      # ha csak bizonyos napokon fusson - Monday Tuesday Wednesday Thursday Friday Saturday Sunday (vesszővel több is)
$INDULASKOR='igen'                   # ha (is) a gép indulásakor fusson
$BELEPESKOR='igen'                   # ha (is) bejelentkezéskor fusson
$SZKRIPT='C:\Szkriptek\napi_riport.ps1'  # ha a feladat megadja a riport-szkript helyét (különben C:\Szkriptek\NEV.ps1)
# ===== PARANCSOK - nem kell átírni =====
# [SZKRIPT] A riport-szkript helye
$F = "C:\Szkriptek\$NEV.ps1"
if ($SZKRIPT) { $F = $SZKRIPT }
# [NEV KIMENET PARANCSOK] A riport-szkript létrehozása
New-Item -ItemType Directory -Path (Split-Path $F), $KIMENET -Force | Out-Null
"`$K = '$KIMENET'", $PARANCSOK | Out-File $F -Encoding UTF8
# [IDO NAPOK] Mikor: naponta, vagy a megadott napokon
if (-not $NAPOK) { $MIKOR = @(New-ScheduledTaskTrigger -Daily -At $IDO) }
if ($NAPOK) { $MIKOR = @(New-ScheduledTaskTrigger -Weekly -DaysOfWeek ($NAPOK -split ',\s*') -At $IDO) }
# [INDULASKOR] A gép indulásakor is
if ($INDULASKOR) { $MIKOR += New-ScheduledTaskTrigger -AtStartup }
# [BELEPESKOR] Bejelentkezéskor is
if ($BELEPESKOR) { $MIKOR += New-ScheduledTaskTrigger -AtLogOn }
# [-] Az ütemezett feladat (SYSTEM nevében) és egy próbafuttatás
$MIT = New-ScheduledTaskAction -Execute 'PowerShell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$F`""
$KI = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
Register-ScheduledTask -TaskName $NEV -Action $MIT -Trigger $MIKOR -Principal $KI -Force | Out-Null
Start-ScheduledTask -TaskName $NEV
for ($i = 0; $i -lt 30 -and (Get-ScheduledTask -TaskName $NEV).State -eq 'Running'; $i++) { Start-Sleep 2 }
# [-] Ellenőrzés (LastTaskResult 0 = sikeres)
'== ELLENORZES =='
Get-ScheduledTaskInfo -TaskName $NEV | Format-List TaskName, LastRunTime, LastTaskResult, NextRunTime
Get-ChildItem $KIMENET | Format-Table Name, Length, LastWriteTime -AutoSize
'@
$SZKRIPT['s18_allapot'] = @'
# 18_allapot.ps1 - SZERVER: állapotfigyelő függvény, ami minden új PowerShell-ablakban elérhető. Újra is futtatható.
# ===== VÁLTOZÓK =====
$PARANCS_NEV='Get-SzerverAllapot'     # ezzel a névvel lehet majd futtatni
$SZOLGALTATASOK='ADWS DNS NTDS DHCPServer W3SVC ftpsvc'       # ezek állapotát mutatja (ADWS DNS NTDS DHCPServer W3SVC ftpsvc LanmanServer)
$LEMEZ_KUSZOB=1                     # ha figyelmeztetni kell a teli lemezre - hány százalék fölött
$NAPLO_SOROK=5                      # ha a rendszernapló utolsó bejegyzései is kellenek - hány darab
# ===== PARANCSOK - nem kell átírni =====
# [-] A függvény szövege
$SOROK = @(
    "function $PARANCS_NEV {"
    '    $cpu = (Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average'
    '    $mem = [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1024)'
    '    "== $env:COMPUTERNAME - $(Get-Date -Format ''yyyy-MM-dd HH:mm:ss'') =="'
    '    "CPU terheles: $cpu %"'
    '    "Szabad memoria: $mem MB"'
    "    Get-Service $((-split $SZOLGALTATASOK) -join ', ') -ErrorAction SilentlyContinue | Format-Table Name, Status -AutoSize"
)
# [LEMEZ_KUSZOB] Figyelmeztetés a teli lemezre
if ($LEMEZ_KUSZOB) { $SOROK += "    Get-Volume | Where-Object { `$_.DriveLetter -and `$_.Size -and (1 - `$_.SizeRemaining / `$_.Size) * 100 -gt $LEMEZ_KUSZOB } | ForEach-Object { `"FIGYELEM: `$(`$_.DriveLetter): $LEMEZ_KUSZOB% folott`" }" }
# [NAPLO_SOROK] A rendszernapló utolsó bejegyzései
if ($NAPLO_SOROK) { $SOROK += "    Get-WinEvent -LogName System -MaxEvents $NAPLO_SOROK | Format-Table TimeCreated, LevelDisplayName, ProviderName, Message" }
$SOROK += '}'
# [PARANCS_NEV] Modulként kerül a helyére: így mindenki bármelyik ablakból futtathatja, távolról is
$M = "C:\Program Files\WindowsPowerShell\Modules\Allapot"
New-Item -ItemType Directory -Path $M -Force | Out-Null
$SOROK | Out-File "$M\Allapot.psm1" -Encoding UTF8
# [-] Ellenőrzés
'== ELLENORZES =='
Import-Module Allapot -Force
& $PARANCS_NEV
'@
$SZKRIPT['s22_ellenorzes'] = @'
# 22_szerver_ellenorzes.ps1 - SZERVER: minden beállítás egy képernyőn
# ===== VÁLTOZÓK =====
# nincs - csak másold be és futtasd
# ===== PARANCSOK - nem kell átírni =====
function cim($c) { "`n---------- $c" }
function van($sz) { (Get-Service $sz -ErrorAction SilentlyContinue).Status -eq 'Running' }
"== $env:COMPUTERNAME - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') =="
cim 'HALOZAT'
Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -ne '127.0.0.1' | Format-Table InterfaceAlias, IPAddress, PrefixLength, PrefixOrigin -AutoSize
cim 'LEMEZEK'
Get-Volume | Where-Object DriveLetter | Sort-Object DriveLetter | Format-Table DriveLetter, FileSystemLabel, @{n='GB'; e={[math]::Round($_.Size / 1GB, 1)}}, @{n='Szabad'; e={[math]::Round($_.SizeRemaining / 1GB, 1)}} -AutoSize
if (van NTDS) {
    cim 'TARTOMANY'
    Get-ADDomain | Format-Table DNSRoot, NetBIOSName, DomainMode -AutoSize
    cim 'FELHASZNALOK'
    Get-ADUser -Filter * | Where-Object SamAccountName -notin 'Administrator', 'Guest', 'krbtgt' | Format-Table SamAccountName, Name, Enabled, @{n='OU'; e={($_.DistinguishedName -split ',')[1]}} -AutoSize
    cim 'CSOPORTOK'
    foreach ($g in Get-ADGroup -Filter * | Where-Object { $_.DistinguishedName -match 'OU=' }) { "$($g.Name): " + (@(Get-ADGroupMember $g | ForEach-Object SamAccountName) -join ' ') }
    cim 'GEPEK'
    Get-ADComputer -Filter * | Format-Table Name, Enabled -AutoSize
    cim 'JELSZOHAZIREND'
    Get-ADDefaultDomainPasswordPolicy | Format-List MinPasswordLength, ComplexityEnabled, PasswordHistoryCount, MaxPasswordAge, LockoutThreshold, LockoutDuration
    cim 'GPO'
    Get-GPO -All | Format-Table DisplayName, GpoStatus -AutoSize
}
if (van DNS) { cim 'DNS'; Get-DnsServerZone | Where-Object { -not $_.IsAutoCreated } | Format-Table ZoneName, ZoneType -AutoSize; "tovabbito: $((Get-DnsServerForwarder).IPAddress -join ' ')" }
if (van DHCPServer) { cim 'DHCP'; Get-DhcpServerv4Scope | Format-Table Name, ScopeId, StartRange, EndRange, State -AutoSize; Get-DhcpServerv4Scope | Get-DhcpServerv4Lease | Format-Table IPAddress, HostName, AddressState -AutoSize }
if (Get-NetNat -ErrorAction SilentlyContinue) { cim 'NAT'; Get-NetNat | Format-Table Name, InternalIPInterfaceAddressPrefix, Active -AutoSize }
cim 'MEGOSZTASOK'
Get-SmbShare | Where-Object { $_.Path -and $_.Path -notlike 'C:\Windows*' -and $_.Path -notmatch '^[A-Z]:\\$' } | Format-Table Name, Path -AutoSize
if (van W3SVC) { cim 'WEB, FTP'; Import-Module WebAdministration; Get-Website | Format-Table Name, State, @{n='Kotes'; e={$_.Bindings.Collection.bindingInformation -join ' '}} -AutoSize }
if (Get-Command Get-FsrmQuota -ErrorAction SilentlyContinue) { cim 'KVOTA, FAJLSZURES'; Get-FsrmQuota | Format-Table Path, @{n='MB'; e={$_.Size / 1MB}}, SoftLimit -AutoSize; Get-FsrmFileScreen | Format-Table Path, IncludeGroup -AutoSize }
cim 'UTEMEZETT FELADATOK'
Get-ScheduledTask -TaskPath '\' | Format-Table TaskName, State -AutoSize
cim 'LEALLT AUTOMATIKUS SZOLGALTATASOK'
Get-Service | Where-Object { $_.StartType -eq 'Automatic' -and $_.Status -ne 'Running' } | Format-Table Name, Status -AutoSize
'@
$SZKRIPT['s23_rendszerinfo'] = @'
# 23_rendszerinfo.ps1 - A gép fő adatai a képernyőre, és ha kell, fájlba. Semmit nem állít át, bármikor futtatható.
# ===== VÁLTOZÓK =====
$CIM='Rendszerinformacio'             # a riport címe
# csak azt kapcsold be, ami a feladatban van
$GEP='igen'                          # ha a gép neve, rendszere, verziója, bekapcsolási ideje kell
$PROCESSZOR='igen'                   # ha a processzor típusa, magjai, terhelése kell
$MEMORIA='igen'                      # ha a memória mérete és szabad része kell
$LEMEZ=1                            # ha a lemezek mérete, szabad helye kell - ennyi % fölött FIGYELEM
$HALOZAT='igen'                      # ha az IP-cím, maszk, MAC-cím, átjáró, DNS kell
$FOLYAMATOK=5                        # ha a legtöbbet használó folyamatok kellenek - hány darab
$SZOLGALTATASOK='W32Time LanmanServer'  # ha a szolgáltatások állapota kell - nevek (a leállt automatikusakat mindig kiírja)
$FELHASZNALOK='igen'                 # ha a felhasználók, a rendszergazdák és a most belépettek kellenek
$NAPLO=10                            # ha a rendszernapló utolsó hibái kellenek - hány darab
$PORTOK='igen'                       # ha a figyelt (nyitott) portok kellenek
$PROGRAMOK='igen'                    # ha a telepített programok, frissítések, szerepkörök kellenek
$TXT='C:\Riport\rendszerinfo.txt'    # ha szövegfájlba is kell - fájl
$CSV='C:\Riport\rendszerinfo.csv'    # ha CSV-fájl kell (Nev;Ertek soronként) - fájl
$HTML='C:\Riport\rendszerinfo.html'  # ha weboldalként is kell - fájl
# ===== PARANCSOK - nem kell átírni =====
# [-] Kiírás: sor = név és érték, lista = táblázat; közben gyűjti a CSV és a HTML tartalmát
$script:ADAT = @(); $script:OLDAL = @()
function fej($C) { "`r`n== $C =="; $script:OLDAL += "<h2>$C</h2>" }
function sor($N, $E) { '{0,-24} {1}' -f "${N}:", $E; $script:ADAT += [pscustomobject]@{ Nev = $N; Ertek = "$E" }; $script:OLDAL += "<p><b>${N}:</b> $E</p>" }
function lista($N, $L) {
    "${N}:"; $script:OLDAL += "<p><b>${N}:</b></p>"
    if ($L) { ($L | Format-Table -AutoSize | Out-String -Width 160).Trim(); $script:OLDAL += $L | ConvertTo-Html -Fragment } else { '(nincs)'; $script:OLDAL += '<p>(nincs)</p>' }
}
$OS = Get-CimInstance Win32_OperatingSystem; $PC = Get-CimInstance Win32_ComputerSystem
function riport {
    "$CIM - $env:COMPUTERNAME - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    # [GEP] A gép és a rendszer
    if ($GEP) {
        fej 'GEP'
        sor 'Gepnev' $env:COMPUTERNAME
        sor 'Rendszer' "$($OS.Caption), $($OS.Version)"
        sor 'Gyarto, tipus' "$($PC.Manufacturer) $($PC.Model)"
        sor 'Tartomany' $(if ($PC.PartOfDomain) { $PC.Domain } else { "nincs, munkacsoport: $($PC.Workgroup)" })
        $fut = (Get-Date) - $OS.LastBootUpTime
        sor 'Bekapcsolva' "$($OS.LastBootUpTime.ToString('yyyy-MM-dd HH:mm:ss')) ota ($($fut.Days) nap $($fut.Hours) ora $($fut.Minutes) perc)"
        sor 'Idozona' (Get-TimeZone).Id
    }
    # [PROCESSZOR] Processzor
    if ($PROCESSZOR) {
        fej 'PROCESSZOR'
        $cpu = @(Get-CimInstance Win32_Processor)
        sor 'Tipus' $cpu[0].Name
        sor 'Processzormagok' ($cpu | Measure-Object NumberOfCores -Sum).Sum
        sor 'Logikai processzorok' ($cpu | Measure-Object NumberOfLogicalProcessors -Sum).Sum
        sor 'Terheles most' "$([math]::Round(($cpu | Measure-Object LoadPercentage -Average).Average)) %"
    }
    # [MEMORIA] Memória: a két érték kilobájtban van, / 1KB = megabájt
    if ($MEMORIA) {
        fej 'MEMORIA'
        sor 'Osszes memoria' "$([math]::Round($OS.TotalVisibleMemorySize / 1KB)) MB"
        sor 'Szabad memoria' "$([math]::Round($OS.FreePhysicalMemory / 1KB)) MB"
        sor 'Foglalt' "$([math]::Round(100 - 100 * $OS.FreePhysicalMemory / $OS.TotalVisibleMemorySize)) %"
    }
    # [LEMEZ] Meghajtók (DriveType 3 = helyi lemez) és fizikai lemezek
    if ($LEMEZ) {
        fej 'LEMEZ'
        $meg = Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Where-Object Size | ForEach-Object {
            [pscustomobject]@{ Meghajto = $_.DeviceID; Cimke = $_.VolumeName; GB = [math]::Round($_.Size / 1GB, 1); SzabadGB = [math]::Round($_.FreeSpace / 1GB, 1); FoglaltSzazalek = [math]::Round(100 - 100 * $_.FreeSpace / $_.Size) }
        }
        lista 'Meghajtok' $meg
        foreach ($m in $meg) { if ($m.FoglaltSzazalek -gt $LEMEZ) { sor 'FIGYELEM' "$($m.Meghajto) $($m.FoglaltSzazalek)% foglalt" } }
        lista 'Fizikai lemezek' (Get-Disk | Sort-Object Number | Select-Object Number, FriendlyName, @{n='GB'; e={[math]::Round($_.Size / 1GB, 1)}}, PartitionStyle, OperationalStatus)
    }
    # [HALOZAT] Kártyánként IP-cím, maszk, MAC-cím; átjáró, DNS, internet
    if ($HALOZAT) {
        fej 'HALOZAT'
        foreach ($k in Get-NetIPConfiguration | Where-Object IPv4Address) {
            sor "Kartya $($k.InterfaceAlias)" "IP: $(@($k.IPv4Address)[0].IPAddress), maszk: /$(@($k.IPv4Address)[0].PrefixLength), MAC: $($k.NetAdapter.MacAddress)"
        }
        sor 'Atjaro' "$((Get-NetRoute -DestinationPrefix 0.0.0.0/0 -ErrorAction SilentlyContinue).NextHop)"
        sor 'DNS' "$((Get-DnsClientServerAddress -AddressFamily IPv4).ServerAddresses | Select-Object -Unique)"
        sor 'Internet' $(if (Test-Connection 8.8.8.8 -Count 1 -Quiet) { 'elerheto' } else { 'nem erheto el' })
    }
    # [FOLYAMATOK] A legtöbb memóriát és processzoridőt használó folyamatok
    if ($FOLYAMATOK) {
        fej 'FOLYAMATOK'
        $f = Get-Process; sor 'Futo folyamatok' $f.Count
        lista "Memoria szerint az elso $FOLYAMATOK" ($f | Sort-Object WorkingSet64 -Descending | Select-Object -First $FOLYAMATOK Id, Name, @{n='MB'; e={[math]::Round($_.WorkingSet64 / 1MB)}})
        lista "Processzorido szerint az elso $FOLYAMATOK" ($f | Sort-Object CPU -Descending | Select-Object -First $FOLYAMATOK Id, Name, @{n='Masodperc'; e={[math]::Round($_.CPU)}})
    }
    # [SZOLGALTATASOK] Fut-e, elindul-e magától
    if ($SZOLGALTATASOK) {
        fej 'SZOLGALTATASOK'
        foreach ($s in $SZOLGALTATASOK -split '\s+') { $x = Get-Service $s -ErrorAction SilentlyContinue; sor $s $(if ($x) { "$($x.Status), inditas: $($x.StartType)" } else { 'nincs ilyen szolgaltatas' }) }
        lista 'Leallt, pedig automatikus' (Get-Service | Where-Object { $_.StartType -eq 'Automatic' -and $_.Status -ne 'Running' } | Select-Object Name, DisplayName)
    }
    # [FELHASZNALOK] Felhasználók (tartományvezérlőn a tartományé), rendszergazdák, ki van bent
    if ($FELHASZNALOK) {
        fej 'FELHASZNALOK'
        if ($PC.DomainRole -ge 4) { lista 'Tartomanyi felhasznalok' (Get-ADUser -Filter * | Select-Object SamAccountName, Name, Enabled) }
        else { lista 'Helyi felhasznalok' (Get-LocalUser | Select-Object Name, Enabled, LastLogon) }
        $cs = ([System.Security.Principal.SecurityIdentifier]'S-1-5-32-544').Translate([System.Security.Principal.NTAccount]).Value.Split('\')[1]
        sor 'Rendszergazdak' (@(net localgroup $cs | Select-Object -Skip 6 | Where-Object { $_ } | Select-Object -SkipLast 1) -join ', ')
        lista 'Most belepve' (Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | ForEach-Object { $g = Invoke-CimMethod -InputObject $_ -MethodName GetOwner; [pscustomobject]@{ Felhasznalo = "$($g.Domain)\$($g.User)"; Mikortol = $_.CreationDate } })
    }
    # [NAPLO] A rendszernapló utolsó hibái (Level 1 = kritikus, 2 = hiba)
    if ($NAPLO) {
        fej 'NAPLO'
        lista "Az utolso $NAPLO hiba" (Get-WinEvent -FilterHashtable @{ LogName = 'System'; Level = 1, 2 } -MaxEvents $NAPLO -ErrorAction SilentlyContinue | Select-Object TimeCreated, Id, ProviderName, @{n='Uzenet'; e={("$($_.Message)" -split '\r?\n')[0]}})
    }
    # [PORTOK] Melyik porton melyik program figyel
    if ($PORTOK) {
        fej 'FIGYELT PORTOK'
        lista 'TCP-portok' (Get-NetTCPConnection -State Listen | Sort-Object LocalPort -Unique | Select-Object LocalPort, @{n='Program'; e={(Get-Process -Id $_.OwningProcess).Name}})
    }
    # [PROGRAMOK] Programok, frissítések, szerveren a szerepkörök
    if ($PROGRAMOK) {
        fej 'PROGRAMOK'
        $R = 'Microsoft\Windows\CurrentVersion\Uninstall\*'
        lista 'Telepitett programok' (Get-ItemProperty "HKLM:\SOFTWARE\$R", "HKLM:\SOFTWARE\WOW6432Node\$R" -ErrorAction SilentlyContinue | Where-Object DisplayName | Sort-Object DisplayName | Select-Object DisplayName, DisplayVersion)
        lista 'Utolso frissitesek' (Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 5 HotFixID, Description, InstalledOn)
        if ($PC.DomainRole -ge 2) { lista 'Szerepkorok' (Get-WindowsFeature | Where-Object { $_.Installed -and $_.FeatureType -eq 'Role' } | Select-Object Name, DisplayName) }
    }
}
foreach ($u in $TXT, $CSV, $HTML) { if ($u -and -not (Test-Path (Split-Path $u))) { New-Item -ItemType Directory -Path (Split-Path $u) -Force | Out-Null } }
$KI = riport; $KI
# [TXT] Szövegfájlba is
if ($TXT) { $KI | Out-File $TXT -Encoding UTF8 }
# [CSV] Nev;Ertek soronként
if ($CSV) { $script:ADAT | Export-Csv $CSV -Delimiter ';' -NoTypeInformation -Encoding UTF8 }
# [HTML] Weboldal
if ($HTML) { ConvertTo-Html -Title $CIM -Body ("<h1>$CIM - $env:COMPUTERNAME - $(Get-Date -Format 'yyyy-MM-dd HH:mm')</h1>" + ($script:OLDAL -join "`r`n")) | Out-File $HTML -Encoding UTF8 }
# [-] Ellenőrzés: a kért fájlok
"`r`n== ELLENORZES =="
foreach ($u in $TXT, $CSV, $HTML) { if ($u) { Get-Item $u | Select-Object FullName, Length } }
'@
$SZKRIPT['k01_dhcp'] = @'
# 01_alap.ps1 - SZERVER vagy KLIENS: időzóna, IP-cím, DNS, gépnév. A végén újraindul.
# ===== VÁLTOZÓK =====
$NEV='KLIENS-01'                        # a gép neve
$IP='dhcp'                 # fix cím/maszk (255.255.255.0 = /24) · ha DHCP-től kap címet: 'dhcp'
$ATJARO='192.168.50.254'              # átjáró, ha nincs: '' (dhcp-nél nem számít)
$DNS='127.0.0.1'                      # szerveren saját maga · kliensen a szerver címe (dhcp-nél nem számít)
$IDOZONA='Central Europe Standard Time'
#$ADMIN_JELSZO='Password123'          # ha a helyi Administrator jelszavát is be kell állítani (a tartomány létrehozása ELŐTT)
#$KARTYA_NEV='Belso'                  # ha a hálózati kártyát át kell nevezni
#$BELSO_IP='172.16.10.1/24'           # ha KÉT kártya van (a szerver az útválasztó): a belső kártya címe · az IP ekkor a külső kártyáé ('dhcp')
#$BELSO_NEV='BELSO'                   # két kártyánál: a belső kártya új neve
#$KULSO_NEV='KULSO'                   # két kártyánál: a külső kártya új neve
#$IPV6_KI='igen'                      # ha az IPv6-ot le kell tiltani
# ===== PARANCSOK - nem kell átírni =====
# [IDOZONA] Időzóna
Set-TimeZone -Id $IDOZONA
# [ADMIN_JELSZO] A rendszergazda jelszava (ebből lesz a tartományi rendszergazdáé)
if ($ADMIN_JELSZO) { Set-LocalUser -Name 'Administrator' -Password (ConvertTo-SecureString $ADMIN_JELSZO -AsPlainText -Force) }
# [-] A kártyák: a külső az, amelyik DHCP-től kapott címet · egy kártyánál az az egy
$KARTYAK = @(Get-NetAdapter | Where-Object Status -eq 'Up' | Sort-Object ifIndex | ForEach-Object Name)
$KULSO = @(Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.PrefixOrigin -eq 'Dhcp' -and $_.InterfaceAlias -in $KARTYAK } | ForEach-Object InterfaceAlias)[0]
if (-not $KULSO) { $KULSO = $KARTYAK[0] }
$BELSO = @($KARTYAK | Where-Object { $_ -ne $KULSO })[0]
function atnevez($Regi, $Uj) { if ($Regi -ne $Uj) { Rename-NetAdapter -Name $Regi -NewName $Uj }; $Uj }
function fixcim($Kartya, $Cim, $Gw) {              # a régi cím és átjáró törlése, utána az új
    $a, $p = $Cim -split '/'
    Remove-NetIPAddress -InterfaceAlias $Kartya -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
    Remove-NetRoute -InterfaceAlias $Kartya -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
    $x = @{}; if ($Gw) { $x.DefaultGateway = $Gw }
    New-NetIPAddress -InterfaceAlias $Kartya -IPAddress $a -PrefixLength $p @x | Out-Null
    Set-DnsClientServerAddress -InterfaceAlias $Kartya -ServerAddresses $DNS
}
# [KARTYA_NEV] A kártya átnevezése
if ($KARTYA_NEV) { $KULSO = atnevez $KULSO $KARTYA_NEV }
# [BELSO_IP BELSO_NEV KULSO_NEV] Két kártya: új nevek, a belső fix címet kap átjáró nélkül, a külső címe nem kerül a DNS-be
if ($BELSO_IP) {
    if ($BELSO_NEV) { $BELSO = atnevez $BELSO $BELSO_NEV }
    if ($KULSO_NEV) { $KULSO = atnevez $KULSO $KULSO_NEV }
    fixcim $BELSO $BELSO_IP ''
    Set-DnsClient -InterfaceAlias $KULSO -RegisterThisConnectionsAddress $false
}
# [IP ATJARO DNS] A kártya címe (két kártyánál a külsőé)
if ($IP -ne 'dhcp') { fixcim $KULSO $IP $ATJARO }
else {
    if ((Get-NetIPInterface -InterfaceAlias $KULSO -AddressFamily IPv4).Dhcp -eq 'Disabled') {      # eddig fix címe volt
        Remove-NetIPAddress -InterfaceAlias $KULSO -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
        Remove-NetRoute -InterfaceAlias $KULSO -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
    }
    Set-NetIPInterface -InterfaceAlias $KULSO -Dhcp Enabled
    Set-DnsClientServerAddress -InterfaceAlias $KULSO -ResetServerAddresses
    if (-not $BELSO_IP) { ipconfig /renew | Out-Null }
}
# [IPV6_KI] IPv6 kikapcsolása minden kártyán
if ($IPV6_KI) { Get-NetAdapter | ForEach-Object { Disable-NetAdapterBinding -Name $_.Name -ComponentID ms_tcpip6 } }
# [-] Ellenőrzés, utána gépnév és újraindítás
'== ELLENORZES =='
Start-Sleep 5
Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -ne '127.0.0.1' | Format-Table InterfaceAlias, IPAddress, PrefixLength, PrefixOrigin -AutoSize
Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Format-Table InterfaceAlias, NextHop -AutoSize
Get-DnsClientServerAddress -AddressFamily IPv4 | Where-Object ServerAddresses | Format-Table InterfaceAlias, ServerAddresses -AutoSize
(Get-TimeZone).Id
if ($env:COMPUTERNAME -ne $NEV) { Rename-Computer -NewName $NEV -Force -WarningAction SilentlyContinue }
"Ujraindul 15 masodperc mulva. Utana: hostname -> $NEV"
Start-Sleep 15
Restart-Computer -Force
'@
$SZKRIPT['k01c_tartomanyba'] = @'
# 01c_tartomanyba.ps1 - KLIENS: belépés a tartományba. A végén újraindul.
# ===== VÁLTOZÓK =====
$TARTOMANY='ceg.local'                # a tartomány neve
$NETBIOS='CEG'                        # a rövid (NetBIOS) neve
$ADMIN_JELSZO='Password123'           # a tartományi Administrator jelszava (NEM a DSRM és NEM a felhasználóé)
$GEP_OU='OU=Gepek,OU=Ceg,DC=ceg,DC=local'  # ha a gépfióknak egy megadott OU-ba kell kerülnie
# ===== PARANCSOK - nem kell átírni =====
# [TARTOMANY] Előbb: a kliens DNS-e megtalálja-e a tartományt
if (-not (Resolve-DnsName $TARTOMANY -Type A -ErrorAction SilentlyContinue)) {
    "HIBA: a $TARTOMANY nev nem oldodik fel. A kliens DNS-e a szerver cime legyen, es a szerver fusson:"
    Get-DnsClientServerAddress -AddressFamily IPv4 | Where-Object ServerAddresses | Format-Table InterfaceAlias, ServerAddresses -AutoSize
    exit
}
$cred = New-Object System.Management.Automation.PSCredential("$NETBIOS\Administrator", (ConvertTo-SecureString $ADMIN_JELSZO -AsPlainText -Force))
$x = @{}
# [GEP_OU] Megadott OU-ba
if ($GEP_OU) { $x.OUPath = $GEP_OU }
# [NETBIOS ADMIN_JELSZO] Belépés a tartományba, újraindítás
Add-Computer -DomainName $TARTOMANY -Credential $cred -Force -ErrorAction Stop @x
'Beleptetve. Ujraindul 10 masodperc mulva. Utana: Other user -> ' + "$NETBIOS\felhasznalo"
Start-Sleep 10
Restart-Computer -Force
'@
$SZKRIPT['k19b_beallitasok'] = @'
# 19b_kliens_beallitasok.ps1 - KLIENS: szkriptházirend, proxy, tűzfalprofil, folyamatlista (rendszergazdai PowerShell). Újra is futtatható.
# ===== VÁLTOZÓK =====
# csak azt kapcsold be, ami a feladatban van
$SZKRIPT_HAZIREND='RemoteSigned'     # ha meg van adva a szkriptfuttatási házirend (ExecutionPolicy)
$PROXY='192.168.50.250:8080'         # ha proxyt kell beállítani - cím:port
$PROXY_KIVETEL='*.ceg.local'         # - ezt ne a proxyn át érje el
#$PROXY_KI='igen'                     # ha a proxyt vissza kell vonni
$NYILVANOS_TILTVA='igen'             # ha a nyilvános (Public) profilon minden bejövő kapcsolat tiltva legyen
$FOLYAMATLISTA='\\ceg-srv\Kozos\kliens_folyamatok.txt'  # ha a futó folyamatok listáját fájlba (megosztásra) kell menteni
$TAVOLI_ASZTAL='CEG\Domain Users'    # ha a tartományi felhasználók távoli asztalon is beléphessenek erre a gépre - csoport
# ===== PARANCSOK - nem kell átírni =====
$REG = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
# [SZKRIPT_HAZIREND] Szkriptfuttatási házirend (ha ebben az ablakban átmenetileg más van érvényben, a parancs hibát dob, pedig beállítja: ezt nyeli el a catch)
if ($SZKRIPT_HAZIREND) { try { Set-ExecutionPolicy -ExecutionPolicy $SZKRIPT_HAZIREND -Scope LocalMachine -Force } catch { } }
# [PROXY PROXY_KIVETEL] Proxy: a bejelentkezett felhasználónak és a rendszernek
if ($PROXY) {
    Set-ItemProperty -Path $REG -Name ProxyEnable -Value 1
    Set-ItemProperty -Path $REG -Name ProxyServer -Value $PROXY
    Set-ItemProperty -Path $REG -Name ProxyOverride -Value "$PROXY_KIVETEL;<local>"
    netsh winhttp set proxy proxy-server="$PROXY" bypass-list="$PROXY_KIVETEL"
}
# [PROXY_KI] Proxy kikapcsolása
if ($PROXY_KI) { Set-ItemProperty -Path $REG -Name ProxyEnable -Value 0; netsh winhttp reset proxy }
# [NYILVANOS_TILTVA] Nyilvános profil: bejövő tiltva
if ($NYILVANOS_TILTVA) { Set-NetFirewallProfile -Profile Public -Enabled True -DefaultInboundAction Block }
# [FOLYAMATLISTA] Futó folyamatok listája
if ($FOLYAMATLISTA) { if (-not (Test-Path (Split-Path $FOLYAMATLISTA))) { New-Item -ItemType Directory -Path (Split-Path $FOLYAMATLISTA) -Force | Out-Null }; Get-Process | Out-File $FOLYAMATLISTA -Encoding UTF8; Get-Item $FOLYAMATLISTA | Format-Table FullName, Length, LastWriteTime -AutoSize }
# [TAVOLI_ASZTAL] Távoli asztal a tartományi felhasználóknak
if ($TAVOLI_ASZTAL) { Add-LocalGroupMember -Group 'Remote Desktop Users' -Member $TAVOLI_ASZTAL -ErrorAction SilentlyContinue }
# [-] Ellenőrzés
'== ELLENORZES =='
Get-ExecutionPolicy -List | Format-Table -AutoSize
Get-ItemProperty -Path $REG | Format-List ProxyEnable, ProxyServer, ProxyOverride
netsh winhttp show proxy
Get-NetFirewallProfile | Format-Table Name, Enabled, DefaultInboundAction -AutoSize
'@
$SZKRIPT['k19b_proxy_ki'] = @'
# 19b_kliens_beallitasok.ps1 - KLIENS: szkriptházirend, proxy, tűzfalprofil, folyamatlista (rendszergazdai PowerShell). Újra is futtatható.
# ===== VÁLTOZÓK =====
# csak azt kapcsold be, ami a feladatban van
#$SZKRIPT_HAZIREND='RemoteSigned'     # ha meg van adva a szkriptfuttatási házirend (ExecutionPolicy)
#$PROXY='192.168.50.250:8080'         # ha proxyt kell beállítani - cím:port
#$PROXY_KIVETEL='*.ceg.local'         # - ezt ne a proxyn át érje el
$PROXY_KI='igen'                     # ha a proxyt vissza kell vonni
#$NYILVANOS_TILTVA='igen'             # ha a nyilvános (Public) profilon minden bejövő kapcsolat tiltva legyen
#$FOLYAMATLISTA='\\ceg-srv\Kozos\kliens_folyamatok.txt'  # ha a futó folyamatok listáját fájlba (megosztásra) kell menteni
#$TAVOLI_ASZTAL='CEG\Domain Users'    # ha a tartományi felhasználók távoli asztalon is beléphessenek erre a gépre - csoport
# ===== PARANCSOK - nem kell átírni =====
$REG = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
# [SZKRIPT_HAZIREND] Szkriptfuttatási házirend (ha ebben az ablakban átmenetileg más van érvényben, a parancs hibát dob, pedig beállítja: ezt nyeli el a catch)
if ($SZKRIPT_HAZIREND) { try { Set-ExecutionPolicy -ExecutionPolicy $SZKRIPT_HAZIREND -Scope LocalMachine -Force } catch { } }
# [PROXY PROXY_KIVETEL] Proxy: a bejelentkezett felhasználónak és a rendszernek
if ($PROXY) {
    Set-ItemProperty -Path $REG -Name ProxyEnable -Value 1
    Set-ItemProperty -Path $REG -Name ProxyServer -Value $PROXY
    Set-ItemProperty -Path $REG -Name ProxyOverride -Value "$PROXY_KIVETEL;<local>"
    netsh winhttp set proxy proxy-server="$PROXY" bypass-list="$PROXY_KIVETEL"
}
# [PROXY_KI] Proxy kikapcsolása
if ($PROXY_KI) { Set-ItemProperty -Path $REG -Name ProxyEnable -Value 0; netsh winhttp reset proxy }
# [NYILVANOS_TILTVA] Nyilvános profil: bejövő tiltva
if ($NYILVANOS_TILTVA) { Set-NetFirewallProfile -Profile Public -Enabled True -DefaultInboundAction Block }
# [FOLYAMATLISTA] Futó folyamatok listája
if ($FOLYAMATLISTA) { if (-not (Test-Path (Split-Path $FOLYAMATLISTA))) { New-Item -ItemType Directory -Path (Split-Path $FOLYAMATLISTA) -Force | Out-Null }; Get-Process | Out-File $FOLYAMATLISTA -Encoding UTF8; Get-Item $FOLYAMATLISTA | Format-Table FullName, Length, LastWriteTime -AutoSize }
# [TAVOLI_ASZTAL] Távoli asztal a tartományi felhasználóknak
if ($TAVOLI_ASZTAL) { Add-LocalGroupMember -Group 'Remote Desktop Users' -Member $TAVOLI_ASZTAL -ErrorAction SilentlyContinue }
# [-] Ellenőrzés
'== ELLENORZES =='
Get-ExecutionPolicy -List | Format-Table -AutoSize
Get-ItemProperty -Path $REG | Format-List ProxyEnable, ProxyServer, ProxyOverride
netsh winhttp show proxy
Get-NetFirewallProfile | Format-Table Name, Enabled, DefaultInboundAction -AutoSize
'@
$SZKRIPT['k20_tavoli'] = @'
# 20_tavoli.ps1 - KLIENS: parancsok futtatása a szerveren távolról (WinRM). A szerveren előbb: 14. blokk, WINRM.
# ===== VÁLTOZÓK =====
$SZERVER='ceg-srv'                    # a szerver neve
# mit futtasson a szerveren - soronként egy parancs (amelyik nem kell, töröld ki a sorát)
$PARANCSOK='Get-PSDrive C | Format-Table Name, @{n="SzabadGB"; e={[math]::Round($_.Free / 1GB, 2)}} -AutoSize
Get-WinEvent -LogName System -MaxEvents 10 | Format-Table TimeCreated, LevelDisplayName, ProviderName -AutoSize
Get-Service ADWS, DNS, NTDS | Format-Table Name, Status -AutoSize'
$FELH='CEG\Administrator'            # ha más nevében kell csatlakozni (nem a bejelentkezett felhasználóéban)
$JELSZO='Password123'                # - annak a jelszava
#$MUNKACSOPORT='igen'                 # ha nincs tartomány: a szerver felvétele a megbízható gépek közé
$KIMENET='C:\szerver_jelentes.txt'   # ha az eredményt fájlba is kell menteni - fájl
# ===== PARANCSOK - nem kell átírni =====
# [MUNKACSOPORT] Megbízható gép (TrustedHosts)
if ($MUNKACSOPORT) { Start-Service WinRM; Set-Item WSMan:\localhost\Client\TrustedHosts -Value $SZERVER -Force }
# [SZERVER] Elérhető-e a WinRM
if (-not (Test-WSMan $SZERVER -ErrorAction SilentlyContinue)) { "HIBA: a $SZERVER WinRM-je nem erheto el (szerveren: 14. blokk, WINRM)"; exit }
$x = @{ ComputerName = $SZERVER }
# [FELH JELSZO] Más felhasználó nevében
if ($FELH) { $x.Credential = New-Object System.Management.Automation.PSCredential($FELH, (ConvertTo-SecureString $JELSZO -AsPlainText -Force)) }
# [PARANCSOK] Futtatás a szerveren
$KI = Invoke-Command @x -ScriptBlock ([scriptblock]::Create("$PARANCSOK")) | Out-String -Width 160
$KI
# [KIMENET] Mentés fájlba
if ($KIMENET) { if (-not (Test-Path (Split-Path $KIMENET))) { New-Item -ItemType Directory -Path (Split-Path $KIMENET) -Force | Out-Null }; $KI | Out-File $KIMENET -Encoding UTF8; Get-Item $KIMENET | Format-Table FullName, Length -AutoSize }
"Interaktiv munkamenet: Enter-PSSession $SZERVER - kilepes: Exit-PSSession"
'@
$SZKRIPT['k21_ellenorzes'] = @'
# 21_kliens_ellenorzes.ps1 - KLIENS: minden próba, OK / HIBA soronként
# ===== VÁLTOZÓK =====
$SZERVER='ceg-srv'                    # a szerver neve (vagy IP-címe)
# csak azt kapcsold be, ami a feladatban van
$TARTOMANYBAN='igen'                 # ha a kliens tartománytag
$INTERNET='igen'                     # ha a kliensnek el kell érnie az internetet (NAT)
$NEVEK='ceg-srv.ceg.local www.ceg.local intranet.ceg.local nyomtato.ceg.local portal.intranet.local'  # ha van DNS - ezeknek a neveknek fel kell oldódniuk
$WEB='http://intranet.ceg.local http://www.ceg.local:8080'  # ha van web - ezeknek az oldalaknak be kell jönniük
#$MEGHAJTOK='K H'                     # ha a felhasználónál meghajtóknak kell megjelenniük - betűk
$IRHAT='\\ceg-srv\Kozos'             # ha van megosztás - ezt a bejelentkezett felhasználónak ÍRNIA kell (több is szóközzel)
#$CSAK_OLVASHAT='\\ceg-srv\HR'        # - ezt olvasnia kell, írnia NEM szabad
#$NEM_LEPHET_BE='\\ceg-srv\Penzugy$'  # - ezt meg se szabad nyitnia
$PORT_NYITVA='21 22 53 80 88 389 443 445 3389 5985 8080'         # ha a portokat is meg kell nézni - ezeknek elérhetőnek kell lenniük
$PORT_ZARVA='23'                # - ezeknek nem
# ===== PARANCSOK - nem kell átírni =====
# [-] A próbák kiírása
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
function jo($Ok, $Mit) { if ($Ok) { "OK    $Mit" } else { "HIBA  $Mit" } }
function port($P) { $c = New-Object Net.Sockets.TcpClient; try { $c.ConnectAsync($SZERVER, [int]$P).Wait(3000) -and $c.Connected } catch { $false } finally { $c.Close() } }
function ir($Ut) { try { 'x' | Out-File "$Ut\proba_$env:USERNAME.txt" -ErrorAction Stop; Remove-Item "$Ut\proba_$env:USERNAME.txt"; $true } catch { $false } }
function lat($Ut) { try { Get-ChildItem $Ut -ErrorAction Stop | Out-Null; $true } catch { $false } }
"== ELLENORZES: $env:COMPUTERNAME, $(whoami) -> $SZERVER, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') =="
jo (Test-Connection $SZERVER -Count 1 -Quiet) "ping $SZERVER"
# [TARTOMANYBAN] Él-e a kapcsolat a tartománnyal
if ($TARTOMANYBAN) {
    $cs = Get-CimInstance Win32_ComputerSystem; jo $cs.PartOfDomain "tartomanytag: $($cs.Domain)"
    jo ($env:USERDOMAIN -ne $env:COMPUTERNAME) "tartomanyi felhasznalokent vagy bent: $(whoami)"
    jo (Resolve-DnsName "_ldap._tcp.dc._msdcs.$($cs.Domain)" -Type SRV -ErrorAction SilentlyContinue) 'a kliens megtalalja a tartomanyvezerlot'
}
# [INTERNET] Internet
if ($INTERNET) { jo (Test-Connection 8.8.8.8 -Count 1 -Quiet) 'internet (ping 8.8.8.8)' }
# [NEVEK] DNS-nevek
foreach ($n in szavak $NEVEK) { $c = @(Resolve-DnsName $n -Type A -ErrorAction SilentlyContinue | Where-Object IPAddress)[0].IPAddress; jo $c "DNS: $n -> $c" }
# [WEB] Weboldalak
foreach ($u in szavak $WEB) { $k = try { (Invoke-WebRequest $u -UseBasicParsing -TimeoutSec 8).StatusCode } catch { 0 }; jo ($k -eq 200) "web: $u ($k)" }
# [MEGHAJTOK] Meghajtók
foreach ($b in szavak $MEGHAJTOK) { jo (Test-Path "${b}:\") "meghajto: ${b}: -> $((Get-SmbMapping -LocalPath "${b}:" -ErrorAction SilentlyContinue).RemotePath)" }
# [IRHAT] Írhatja
foreach ($m in szavak $IRHAT) { jo (ir $m) "irhatja: $m" }
# [CSAK_OLVASHAT] Csak olvashatja
foreach ($m in szavak $CSAK_OLVASHAT) { jo ((lat $m) -and -not (ir $m)) "csak olvashatja: $m" }
# [NEM_LEPHET_BE] Nem nyithatja meg
foreach ($m in szavak $NEM_LEPHET_BE) { jo (-not (lat $m)) "nem nyithatja meg: $m" }
# [PORT_NYITVA] Nyitott portok
foreach ($p in szavak $PORT_NYITVA) { jo (port $p) "port nyitva: $p" }
# [PORT_ZARVA] Zárt portok
foreach ($p in szavak $PORT_ZARVA) { jo (-not (port $p)) "port zarva: $p" }
'@
$SZKRIPT['k19_anna'] = @'
# 19_kliens_meghajtok.ps1 - KLIENS: hálózati meghajtók. A FELHASZNÁLÓKÉNT belépve, SIMA (nem rendszergazdai) PowerShellben futtasd!
# ===== VÁLTOZÓK =====
$SZERVER='ceg-srv'                    # a szerver neve vagy IP-címe
# soronként egy meghajtó:  betű:megosztás neve
$MEGHAJTOK='K:Kozos
P:Penzugy$'
#$FELH='CEG-SRV\kiss.anna'            # ha más nevében kell csatolni (munkacsoport) - SZERVER\felhasználó
#$JELSZO='Password123'                # - annak a jelszava
# ===== PARANCSOK - nem kell átírni =====
# [-] Elérhető-e a szerver megosztása (445-ös port)
if (-not (Test-NetConnection $SZERVER -Port 445 -WarningAction SilentlyContinue).TcpTestSucceeded) { "HIBA: a $SZERVER 445-os portja nem erheto el"; exit }
# [FELH JELSZO] Belépési adatok mentése: újraindítás után is kapcsolódik
if ($FELH) { cmdkey "/add:$SZERVER" "/user:$FELH" "/pass:$JELSZO" }
# [SZERVER MEGHAJTOK] Csatolás, újraindítás után is megmarad
foreach ($s in $MEGHAJTOK -split '\r?\n' | Where-Object { $_.Trim() }) {
    $b, $m = $s.Trim() -split ':'
    if (Get-SmbMapping -LocalPath "${b}:" -ErrorAction SilentlyContinue) { Remove-SmbMapping -LocalPath "${b}:" -Force -UpdateProfile }
    New-SmbMapping -LocalPath "${b}:" -RemotePath "\\$SZERVER\$m" -Persistent $true | Out-Null
}
# [-] Ellenőrzés: írható-e
'== ELLENORZES =='
"$(whoami)"
foreach ($d in Get-SmbMapping) {
    $f = "$($d.LocalPath)\proba_$env:USERNAME.txt"
    try { 'x' | Out-File $f -ErrorAction Stop; Remove-Item $f; $j = 'irhato' } catch { $j = 'csak olvashato' }
    "$($d.LocalPath) -> $($d.RemotePath) - $($d.Status) - $j"
}
'@
$SZKRIPT['k21_anna'] = @'
# 21_kliens_ellenorzes.ps1 - KLIENS: minden próba, OK / HIBA soronként
# ===== VÁLTOZÓK =====
$SZERVER='ceg-srv'                    # a szerver neve (vagy IP-címe)
# csak azt kapcsold be, ami a feladatban van
$TARTOMANYBAN='igen'                 # ha a kliens tartománytag
#$INTERNET='igen'                     # ha a kliensnek el kell érnie az internetet (NAT)
#$NEVEK='ceg-srv.ceg.local www.ceg.local'  # ha van DNS - ezeknek a neveknek fel kell oldódniuk
#$WEB='http://intranet.ceg.local http://www.ceg.local:8080'  # ha van web - ezeknek az oldalaknak be kell jönniük
$MEGHAJTOK='K P'                     # ha a felhasználónál meghajtóknak kell megjelenniük - betűk
$IRHAT='\\ceg-srv\Kozos \\ceg-srv\Penzugy$'             # ha van megosztás - ezt a bejelentkezett felhasználónak ÍRNIA kell (több is szóközzel)
$CSAK_OLVASHAT='\\ceg-srv\HR'        # - ezt olvasnia kell, írnia NEM szabad
$NEM_LEPHET_BE='\\ceg-srv\Acl'  # - ezt meg se szabad nyitnia
#$PORT_NYITVA='53 88 389 445'         # ha a portokat is meg kell nézni - ezeknek elérhetőnek kell lenniük
#$PORT_ZARVA='23 3306'                # - ezeknek nem
# ===== PARANCSOK - nem kell átírni =====
# [-] A próbák kiírása
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
function jo($Ok, $Mit) { if ($Ok) { "OK    $Mit" } else { "HIBA  $Mit" } }
function port($P) { $c = New-Object Net.Sockets.TcpClient; try { $c.ConnectAsync($SZERVER, [int]$P).Wait(3000) -and $c.Connected } catch { $false } finally { $c.Close() } }
function ir($Ut) { try { 'x' | Out-File "$Ut\proba_$env:USERNAME.txt" -ErrorAction Stop; Remove-Item "$Ut\proba_$env:USERNAME.txt"; $true } catch { $false } }
function lat($Ut) { try { Get-ChildItem $Ut -ErrorAction Stop | Out-Null; $true } catch { $false } }
"== ELLENORZES: $env:COMPUTERNAME, $(whoami) -> $SZERVER, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') =="
jo (Test-Connection $SZERVER -Count 1 -Quiet) "ping $SZERVER"
# [TARTOMANYBAN] Él-e a kapcsolat a tartománnyal
if ($TARTOMANYBAN) {
    $cs = Get-CimInstance Win32_ComputerSystem; jo $cs.PartOfDomain "tartomanytag: $($cs.Domain)"
    jo ($env:USERDOMAIN -ne $env:COMPUTERNAME) "tartomanyi felhasznalokent vagy bent: $(whoami)"
    jo (Resolve-DnsName "_ldap._tcp.dc._msdcs.$($cs.Domain)" -Type SRV -ErrorAction SilentlyContinue) 'a kliens megtalalja a tartomanyvezerlot'
}
# [INTERNET] Internet
if ($INTERNET) { jo (Test-Connection 8.8.8.8 -Count 1 -Quiet) 'internet (ping 8.8.8.8)' }
# [NEVEK] DNS-nevek
foreach ($n in szavak $NEVEK) { $c = @(Resolve-DnsName $n -Type A -ErrorAction SilentlyContinue | Where-Object IPAddress)[0].IPAddress; jo $c "DNS: $n -> $c" }
# [WEB] Weboldalak
foreach ($u in szavak $WEB) { $k = try { (Invoke-WebRequest $u -UseBasicParsing -TimeoutSec 8).StatusCode } catch { 0 }; jo ($k -eq 200) "web: $u ($k)" }
# [MEGHAJTOK] Meghajtók
foreach ($b in szavak $MEGHAJTOK) { jo (Test-Path "${b}:\") "meghajto: ${b}: -> $((Get-SmbMapping -LocalPath "${b}:" -ErrorAction SilentlyContinue).RemotePath)" }
# [IRHAT] Írhatja
foreach ($m in szavak $IRHAT) { jo (ir $m) "irhatja: $m" }
# [CSAK_OLVASHAT] Csak olvashatja
foreach ($m in szavak $CSAK_OLVASHAT) { jo ((lat $m) -and -not (ir $m)) "csak olvashatja: $m" }
# [NEM_LEPHET_BE] Nem nyithatja meg
foreach ($m in szavak $NEM_LEPHET_BE) { jo (-not (lat $m)) "nem nyithatja meg: $m" }
# [PORT_NYITVA] Nyitott portok
foreach ($p in szavak $PORT_NYITVA) { jo (port $p) "port nyitva: $p" }
# [PORT_ZARVA] Zárt portok
foreach ($p in szavak $PORT_ZARVA) { jo (-not (port $p)) "port zarva: $p" }
'@
$SZKRIPT['k13_ido'] = @'
# 13_ido.ps1 - SZERVER vagy KLIENS: időszerver (NTP). Újra is futtatható.
# ===== VÁLTOZÓK =====
# az egyik sort kapcsold be: szerveren a KISZOLGAL-t, kliensen a FORRAS-t (tartományban a kliens magától a szervertől veszi az időt)
#$KISZOLGAL='192.168.50.0/24'         # ha EZ a gép az időszerver - ez a háló kérdezheti
#$KULSO_FORRAS='hu.pool.ntp.org'      # - ha az időszerver az internetről szinkronizáljon
$FORRAS='192.168.50.1'               # ha EZ a gép kliens - ettől a szervertől veszi az időt
# ===== PARANCSOK - nem kell átírni =====
Set-Service w32time -StartupType Automatic; Start-Service w32time
# [KISZOLGAL KULSO_FORRAS] Időszerver, tűzfal: 123/udp
if ($KISZOLGAL) {
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpServer' -Name Enabled -Value 1
    if ($KULSO_FORRAS) { w32tm /config "/manualpeerlist:$KULSO_FORRAS,0x8" /syncfromflags:manual /reliable:yes /update }
    if (-not $KULSO_FORRAS) { w32tm /config /reliable:yes /update }
    if (-not (Get-NetFirewallRule -DisplayName 'NTP' -ErrorAction SilentlyContinue)) { New-NetFirewallRule -DisplayName 'NTP' -Direction Inbound -Protocol UDP -LocalPort 123 -RemoteAddress $KISZOLGAL -Action Allow | Out-Null }
}
# [FORRAS] Kliens
if ($FORRAS) { w32tm /config "/manualpeerlist:$FORRAS,0x8" /syncfromflags:manual /update }
# [-] Virtuális gépben a gazdagép ideje ne nyomja el a megadott forrást; újraindítás, szinkronizálás
$VMIC = 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\VMICTimeProvider'
if (($KULSO_FORRAS -or $FORRAS) -and (Test-Path $VMIC)) { Set-ItemProperty $VMIC -Name Enabled -Value 0 }
Restart-Service w32time
foreach ($i in 1..6) { Start-Sleep 5; $ki = w32tm /resync /force; if ("$ki" -match 'success') { break } }
$ki
# [-] Ellenőrzés
'== ELLENORZES =='
w32tm /query /source
w32tm /query /status
'@
$SZKRIPT['k23_rendszerinfo'] = @'
# 23_rendszerinfo.ps1 - A gép fő adatai a képernyőre, és ha kell, fájlba. Semmit nem állít át, bármikor futtatható.
# ===== VÁLTOZÓK =====
$CIM='Rendszerinformacio'             # a riport címe
# csak azt kapcsold be, ami a feladatban van
$GEP='igen'                          # ha a gép neve, rendszere, verziója, bekapcsolási ideje kell
$PROCESSZOR='igen'                   # ha a processzor típusa, magjai, terhelése kell
$MEMORIA='igen'                      # ha a memória mérete és szabad része kell
$LEMEZ=1                            # ha a lemezek mérete, szabad helye kell - ennyi % fölött FIGYELEM
$HALOZAT='igen'                      # ha az IP-cím, maszk, MAC-cím, átjáró, DNS kell
$FOLYAMATOK=5                        # ha a legtöbbet használó folyamatok kellenek - hány darab
$SZOLGALTATASOK='W32Time LanmanServer'  # ha a szolgáltatások állapota kell - nevek (a leállt automatikusakat mindig kiírja)
$FELHASZNALOK='igen'                 # ha a felhasználók, a rendszergazdák és a most belépettek kellenek
$NAPLO=10                            # ha a rendszernapló utolsó hibái kellenek - hány darab
$PORTOK='igen'                       # ha a figyelt (nyitott) portok kellenek
$PROGRAMOK='igen'                    # ha a telepített programok, frissítések, szerepkörök kellenek
$TXT='C:\Riport\rendszerinfo.txt'    # ha szövegfájlba is kell - fájl
$CSV='C:\Riport\rendszerinfo.csv'    # ha CSV-fájl kell (Nev;Ertek soronként) - fájl
$HTML='C:\Riport\rendszerinfo.html'  # ha weboldalként is kell - fájl
# ===== PARANCSOK - nem kell átírni =====
# [-] Kiírás: sor = név és érték, lista = táblázat; közben gyűjti a CSV és a HTML tartalmát
$script:ADAT = @(); $script:OLDAL = @()
function fej($C) { "`r`n== $C =="; $script:OLDAL += "<h2>$C</h2>" }
function sor($N, $E) { '{0,-24} {1}' -f "${N}:", $E; $script:ADAT += [pscustomobject]@{ Nev = $N; Ertek = "$E" }; $script:OLDAL += "<p><b>${N}:</b> $E</p>" }
function lista($N, $L) {
    "${N}:"; $script:OLDAL += "<p><b>${N}:</b></p>"
    if ($L) { ($L | Format-Table -AutoSize | Out-String -Width 160).Trim(); $script:OLDAL += $L | ConvertTo-Html -Fragment } else { '(nincs)'; $script:OLDAL += '<p>(nincs)</p>' }
}
$OS = Get-CimInstance Win32_OperatingSystem; $PC = Get-CimInstance Win32_ComputerSystem
function riport {
    "$CIM - $env:COMPUTERNAME - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    # [GEP] A gép és a rendszer
    if ($GEP) {
        fej 'GEP'
        sor 'Gepnev' $env:COMPUTERNAME
        sor 'Rendszer' "$($OS.Caption), $($OS.Version)"
        sor 'Gyarto, tipus' "$($PC.Manufacturer) $($PC.Model)"
        sor 'Tartomany' $(if ($PC.PartOfDomain) { $PC.Domain } else { "nincs, munkacsoport: $($PC.Workgroup)" })
        $fut = (Get-Date) - $OS.LastBootUpTime
        sor 'Bekapcsolva' "$($OS.LastBootUpTime.ToString('yyyy-MM-dd HH:mm:ss')) ota ($($fut.Days) nap $($fut.Hours) ora $($fut.Minutes) perc)"
        sor 'Idozona' (Get-TimeZone).Id
    }
    # [PROCESSZOR] Processzor
    if ($PROCESSZOR) {
        fej 'PROCESSZOR'
        $cpu = @(Get-CimInstance Win32_Processor)
        sor 'Tipus' $cpu[0].Name
        sor 'Processzormagok' ($cpu | Measure-Object NumberOfCores -Sum).Sum
        sor 'Logikai processzorok' ($cpu | Measure-Object NumberOfLogicalProcessors -Sum).Sum
        sor 'Terheles most' "$([math]::Round(($cpu | Measure-Object LoadPercentage -Average).Average)) %"
    }
    # [MEMORIA] Memória: a két érték kilobájtban van, / 1KB = megabájt
    if ($MEMORIA) {
        fej 'MEMORIA'
        sor 'Osszes memoria' "$([math]::Round($OS.TotalVisibleMemorySize / 1KB)) MB"
        sor 'Szabad memoria' "$([math]::Round($OS.FreePhysicalMemory / 1KB)) MB"
        sor 'Foglalt' "$([math]::Round(100 - 100 * $OS.FreePhysicalMemory / $OS.TotalVisibleMemorySize)) %"
    }
    # [LEMEZ] Meghajtók (DriveType 3 = helyi lemez) és fizikai lemezek
    if ($LEMEZ) {
        fej 'LEMEZ'
        $meg = Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Where-Object Size | ForEach-Object {
            [pscustomobject]@{ Meghajto = $_.DeviceID; Cimke = $_.VolumeName; GB = [math]::Round($_.Size / 1GB, 1); SzabadGB = [math]::Round($_.FreeSpace / 1GB, 1); FoglaltSzazalek = [math]::Round(100 - 100 * $_.FreeSpace / $_.Size) }
        }
        lista 'Meghajtok' $meg
        foreach ($m in $meg) { if ($m.FoglaltSzazalek -gt $LEMEZ) { sor 'FIGYELEM' "$($m.Meghajto) $($m.FoglaltSzazalek)% foglalt" } }
        lista 'Fizikai lemezek' (Get-Disk | Sort-Object Number | Select-Object Number, FriendlyName, @{n='GB'; e={[math]::Round($_.Size / 1GB, 1)}}, PartitionStyle, OperationalStatus)
    }
    # [HALOZAT] Kártyánként IP-cím, maszk, MAC-cím; átjáró, DNS, internet
    if ($HALOZAT) {
        fej 'HALOZAT'
        foreach ($k in Get-NetIPConfiguration | Where-Object IPv4Address) {
            sor "Kartya $($k.InterfaceAlias)" "IP: $(@($k.IPv4Address)[0].IPAddress), maszk: /$(@($k.IPv4Address)[0].PrefixLength), MAC: $($k.NetAdapter.MacAddress)"
        }
        sor 'Atjaro' "$((Get-NetRoute -DestinationPrefix 0.0.0.0/0 -ErrorAction SilentlyContinue).NextHop)"
        sor 'DNS' "$((Get-DnsClientServerAddress -AddressFamily IPv4).ServerAddresses | Select-Object -Unique)"
        sor 'Internet' $(if (Test-Connection 8.8.8.8 -Count 1 -Quiet) { 'elerheto' } else { 'nem erheto el' })
    }
    # [FOLYAMATOK] A legtöbb memóriát és processzoridőt használó folyamatok
    if ($FOLYAMATOK) {
        fej 'FOLYAMATOK'
        $f = Get-Process; sor 'Futo folyamatok' $f.Count
        lista "Memoria szerint az elso $FOLYAMATOK" ($f | Sort-Object WorkingSet64 -Descending | Select-Object -First $FOLYAMATOK Id, Name, @{n='MB'; e={[math]::Round($_.WorkingSet64 / 1MB)}})
        lista "Processzorido szerint az elso $FOLYAMATOK" ($f | Sort-Object CPU -Descending | Select-Object -First $FOLYAMATOK Id, Name, @{n='Masodperc'; e={[math]::Round($_.CPU)}})
    }
    # [SZOLGALTATASOK] Fut-e, elindul-e magától
    if ($SZOLGALTATASOK) {
        fej 'SZOLGALTATASOK'
        foreach ($s in $SZOLGALTATASOK -split '\s+') { $x = Get-Service $s -ErrorAction SilentlyContinue; sor $s $(if ($x) { "$($x.Status), inditas: $($x.StartType)" } else { 'nincs ilyen szolgaltatas' }) }
        lista 'Leallt, pedig automatikus' (Get-Service | Where-Object { $_.StartType -eq 'Automatic' -and $_.Status -ne 'Running' } | Select-Object Name, DisplayName)
    }
    # [FELHASZNALOK] Felhasználók (tartományvezérlőn a tartományé), rendszergazdák, ki van bent
    if ($FELHASZNALOK) {
        fej 'FELHASZNALOK'
        if ($PC.DomainRole -ge 4) { lista 'Tartomanyi felhasznalok' (Get-ADUser -Filter * | Select-Object SamAccountName, Name, Enabled) }
        else { lista 'Helyi felhasznalok' (Get-LocalUser | Select-Object Name, Enabled, LastLogon) }
        $cs = ([System.Security.Principal.SecurityIdentifier]'S-1-5-32-544').Translate([System.Security.Principal.NTAccount]).Value.Split('\')[1]
        sor 'Rendszergazdak' (@(net localgroup $cs | Select-Object -Skip 6 | Where-Object { $_ } | Select-Object -SkipLast 1) -join ', ')
        lista 'Most belepve' (Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | ForEach-Object { $g = Invoke-CimMethod -InputObject $_ -MethodName GetOwner; [pscustomobject]@{ Felhasznalo = "$($g.Domain)\$($g.User)"; Mikortol = $_.CreationDate } })
    }
    # [NAPLO] A rendszernapló utolsó hibái (Level 1 = kritikus, 2 = hiba)
    if ($NAPLO) {
        fej 'NAPLO'
        lista "Az utolso $NAPLO hiba" (Get-WinEvent -FilterHashtable @{ LogName = 'System'; Level = 1, 2 } -MaxEvents $NAPLO -ErrorAction SilentlyContinue | Select-Object TimeCreated, Id, ProviderName, @{n='Uzenet'; e={("$($_.Message)" -split '\r?\n')[0]}})
    }
    # [PORTOK] Melyik porton melyik program figyel
    if ($PORTOK) {
        fej 'FIGYELT PORTOK'
        lista 'TCP-portok' (Get-NetTCPConnection -State Listen | Sort-Object LocalPort -Unique | Select-Object LocalPort, @{n='Program'; e={(Get-Process -Id $_.OwningProcess).Name}})
    }
    # [PROGRAMOK] Programok, frissítések, szerveren a szerepkörök
    if ($PROGRAMOK) {
        fej 'PROGRAMOK'
        $R = 'Microsoft\Windows\CurrentVersion\Uninstall\*'
        lista 'Telepitett programok' (Get-ItemProperty "HKLM:\SOFTWARE\$R", "HKLM:\SOFTWARE\WOW6432Node\$R" -ErrorAction SilentlyContinue | Where-Object DisplayName | Sort-Object DisplayName | Select-Object DisplayName, DisplayVersion)
        lista 'Utolso frissitesek' (Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 5 HotFixID, Description, InstalledOn)
        if ($PC.DomainRole -ge 2) { lista 'Szerepkorok' (Get-WindowsFeature | Where-Object { $_.Installed -and $_.FeatureType -eq 'Role' } | Select-Object Name, DisplayName) }
    }
}
foreach ($u in $TXT, $CSV, $HTML) { if ($u -and -not (Test-Path (Split-Path $u))) { New-Item -ItemType Directory -Path (Split-Path $u) -Force | Out-Null } }
$KI = riport; $KI
# [TXT] Szövegfájlba is
if ($TXT) { $KI | Out-File $TXT -Encoding UTF8 }
# [CSV] Nev;Ertek soronként
if ($CSV) { $script:ADAT | Export-Csv $CSV -Delimiter ';' -NoTypeInformation -Encoding UTF8 }
# [HTML] Weboldal
if ($HTML) { ConvertTo-Html -Title $CIM -Body ("<h1>$CIM - $env:COMPUTERNAME - $(Get-Date -Format 'yyyy-MM-dd HH:mm')</h1>" + ($script:OLDAL -join "`r`n")) | Out-File $HTML -Encoding UTF8 }
# [-] Ellenőrzés: a kért fájlok
"`r`n== ELLENORZES =="
foreach ($u in $TXT, $CSV, $HTML) { if ($u) { Get-Item $u | Select-Object FullName, Length } }
'@
$SZKRIPT['k15_tuzfal'] = @'
# 15_tuzfal.ps1 - SZERVER vagy KLIENS: tűzfalszabályok. Újra is futtatható.
# ===== VÁLTOZÓK =====
# soronként egy engedély:  port/protokoll | honnan     ('honnan' nélkül: bárhonnan) · több port: 800,8443/tcp · tartomány: 50000-50100/tcp
$ENGEDELY='8080/tcp'
#$BE='igen'                           # ha a tűzfalat mindhárom profilon be kell kapcsolni
#$KI='igen'                           # ha a feladat szerint a tűzfal legyen teljesen kikapcsolva
#$BEJOVO_TILTVA='Public'              # ha egy profilon minden bejövő kapcsolat tiltva legyen - Public, Private vagy Domain
#$PING_CSAK='192.168.50.0/24'         # ha pingelni csak erről a hálóról lehet
$PING_TILTAS='igen'                  # ha a gép senkinek ne válaszoljon pingre
#$KIFELE_TILTVA='25/tcp 23/tcp'       # ha a gépről KIFELÉ tiltani kell portokat
# ===== PARANCSOK - nem kell átírni =====
# [-] A szabályok neve "Vizsga ..." - minden futás ezeket törli, és elölről építi fel
function sorok($s) { $s -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
function szavak($s) { "$s" -split '\s+' | Where-Object { $_ } }
Get-NetFirewallRule -DisplayName 'Vizsga *' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
# [BE] Tűzfal bekapcsolása
if ($BE) { Set-NetFirewallProfile -Profile Domain, Private, Public -Enabled True }
# [KI] Tűzfal kikapcsolása
if ($KI) { Set-NetFirewallProfile -Profile Domain, Private, Public -Enabled False }
# [ENGEDELY] Engedélyezett portok
foreach ($s in sorok $ENGEDELY) {
    $p, $h = $s -split '\|' | ForEach-Object { $_.Trim() }; $port, $prot = $p -split '/'
    $x = @{}; if ($h) { $x.RemoteAddress = $h }
    New-NetFirewallRule -DisplayName "Vizsga be $p" -Direction Inbound -Protocol $prot -LocalPort ($port -split ',') -Action Allow @x | Out-Null
    # ha ezt a portot egy másik szabály (webszerver, megosztás) már megnyitotta, az is csak innen engedjen
    if ($h) {
        Get-NetFirewallPortFilter -Protocol $prot.ToUpper() | Where-Object { $_.LocalPort -in ($port -split ',') } | Get-NetFirewallRule |
            Where-Object { $_.Direction -eq 'Inbound' -and $_.Action -eq 'Allow' } | Set-NetFirewallRule -RemoteAddress $h
    }
}
# [BEJOVO_TILTVA] Minden bejövő tiltva egy profilon
if ($BEJOVO_TILTVA) { Set-NetFirewallProfile -Profile $BEJOVO_TILTVA -DefaultInboundAction Block -Enabled True }
# [PING_CSAK] Ping csak a helyi hálózatból: a gyári ping-szabályok ki (a tartományvezérlőé is), helyettük egy saját
if ($PING_CSAK) {
    Get-NetFirewallPortFilter -Protocol ICMPv4 | Where-Object { "$($_.IcmpType)" -match '^(8|Any)' } | Get-NetFirewallRule |
        Where-Object { $_.Direction -eq 'Inbound' -and $_.Enabled -eq 'True' } | Disable-NetFirewallRule
    New-NetFirewallRule -DisplayName 'Vizsga ping a helyi halozatbol' -Direction Inbound -Protocol ICMPv4 -IcmpType 8 -RemoteAddress $PING_CSAK -Action Allow | Out-Null
}
# [PING_TILTAS] Ping tiltása
if ($PING_TILTAS) { New-NetFirewallRule -DisplayName 'Vizsga ping tiltva' -Direction Inbound -Protocol ICMPv4 -IcmpType 8 -Action Block | Out-Null }
# [KIFELE_TILTVA] Kimenő portok tiltása
foreach ($s in szavak $KIFELE_TILTVA) { $port, $prot = $s -split '/'; New-NetFirewallRule -DisplayName "Vizsga ki $s" -Direction Outbound -Protocol $prot -RemotePort $port -Action Block | Out-Null }
# [-] Ellenőrzés
'== ELLENORZES =='
Get-NetFirewallProfile | Format-Table Name, Enabled, DefaultInboundAction -AutoSize
Get-NetFirewallRule -DisplayName 'Vizsga *' -ErrorAction SilentlyContinue | Format-Table DisplayName, Direction, Action, @{n='Port'; e={($_ | Get-NetFirewallPortFilter).LocalPort}}, @{n='Honnan'; e={($_ | Get-NetFirewallAddressFilter).RemoteAddress}} -AutoSize
'@
$SZKRIPT['90_raid5'] = @'
function p($Mit, [scriptblock]$B) { try { $r = & $B; if ($r) { "OK    $Mit" } else { "HIBA  $Mit" } } catch { "HIBA  $Mit  -> $($_.Exception.Message)" } }
p '5: RAID 5 kész és rendben' { $v = Get-VirtualDisk -FriendlyName 'RAID5'; "$($v.ResiliencySettingName)" -eq 'Parity' -and "$($v.HealthStatus)" -eq 'Healthy' }
p '5: egy tartalék lemez' { @(Get-StoragePool -IsPrimordial $false | Get-PhysicalDisk | Where-Object { "$($_.Usage)" -like 'Hot*' }).Count -eq 1 }
p '5: R: meghajtó, RAID5 címkével' { (Get-Volume -DriveLetter R).FileSystemLabel -eq 'RAID5' }
'@
$SZKRIPT['91_mcs_szerver'] = @'
function p($Mit, [scriptblock]$B) { try { $r = & $B; if ($r) { "OK    $Mit" } else { "HIBA  $Mit" } } catch { "HIBA  $Mit  -> $($_.Exception.Message)" } }
function tagok($Cs) { @(Get-LocalGroupMember -Group $Cs | ForEach-Object { ($_.Name -split '\\')[-1] }) }
p '1: gépnév' { $env:COMPUTERNAME -eq 'CEG-SRV' }
p '1: belső kártya: BELSO, 192.168.50.1/24' { $a = Get-NetIPAddress -InterfaceAlias BELSO -AddressFamily IPv4; $a.IPAddress -eq '192.168.50.1' -and $a.PrefixLength -eq 24 }
p '1: külső kártya: KULSO, DHCP-s, nem megy a DNS-be' { "$((Get-NetIPInterface -InterfaceAlias KULSO -AddressFamily IPv4).Dhcp)" -eq 'Enabled' -and -not (Get-DnsClient -InterfaceAlias KULSO).RegisterThisConnectionsAddress }
p '1: időzóna' { (Get-TimeZone).Id -eq 'Central Europe Standard Time' }
p '2/B: csoportok és tagok' { (tagok Gazdasagi) -contains 'gazd1' -and (tagok Gazdasagi) -contains 'gazd2' -and (tagok IT) -contains 'it1' }
p '2/B: üres csoport' { (Get-LocalGroup Ures) -and -not (tagok Ures) }
p '2/B: teljes név, ékezettel' { (Get-LocalUser it1).FullName -eq 'Nagy Béla' }
p '2/B: helyi rendszergazda' { (tagok Administrators) -contains 'it1' }
p '2/B: távoli asztal' { (tagok 'Remote Desktop Users') -contains 'it1' }
p '2/B: nem változtathat jelszót' { -not (Get-LocalUser gazd1).UserMayChangePassword }
p '2/B: letiltott fiók' { -not (Get-LocalUser gazd2).Enabled }
p '7 (munkacsoport): jogok' { $a = (Get-Acl F:\Munka\Gazdasagi).Access; "$(($a | Where-Object { $_.IdentityReference.Value -like '*\Gazdasagi' }).FileSystemRights)" -match 'Modify' -and -not ($a | Where-Object { $_.IdentityReference.Value -eq 'BUILTIN\Users' }) }
p '7 (munkacsoport): mindenki csak olvas' { "$(((Get-Acl F:\Munka\Kozos).Access | Where-Object { $_.IdentityReference.Value -eq 'BUILTIN\Users' }).FileSystemRights)" -match 'ReadAndExecute' }
p '7 (munkacsoport): rejtett megosztás' { (Get-SmbShare -Name 'IT$').Path -eq 'F:\Munka\IT' }
p '7: lemezkvóta felhasználónként' { (fsutil quota query F: | Out-String) -match 'gazd1' }
p '7 (munkacsoport): jogpróba a felhasználók nevében' { $t = @(Import-Csv C:\jogteszt.csv -Delimiter ';' | ForEach-Object { "$($_.Nev)/$($_.Megosztas)/$($_.Olvas)/$($_.Ir)" }); $t -contains 'gazd1/Gazdasagi/igen/igen' -and $t -contains 'gazd1/IT$/nem/nem' -and $t -contains 'gazd1/Kozos/igen/nem' -and $t -contains 'it1/IT$/igen/igen' }
'@
$SZKRIPT['91_mcs_takarit'] = @'
foreach ($n in 'Gazdasagi', 'IT$', 'Kozos') { Remove-SmbShare -Name $n -Force }
Remove-Item F:\Munka -Recurse -Force
fsutil quota disable F:
foreach ($u in 'gazd1', 'gazd2', 'it1') { Remove-LocalUser -Name $u }
foreach ($g in 'Gazdasagi', 'IT', 'Ures') { Remove-LocalGroup -Name $g }
'kesz'
'@
$SZKRIPT['92_szerver'] = @'
$DN = 'DC=ceg,DC=local'; $S = '192.168.50.0'; Import-Module WebAdministration
Add-Type -AssemblyName System.DirectoryServices.AccountManagement
function p($Mit, [scriptblock]$B) { try { $r = & $B; if ($r) { "OK    $Mit" } else { "HIBA  $Mit" } } catch { "HIBA  $Mit  -> $($_.Exception.Message)" } }
function belep($N, $J) { (New-Object System.DirectoryServices.AccountManagement.PrincipalContext('Domain')).ValidateCredentials($N, $J) }
function f($N) { Get-ADUser $N -Properties * }
function tagja($Cs) { @(Get-ADGroupMember $Cs | ForEach-Object SamAccountName) }
function ns($N, $T) { Resolve-DnsName $N -Type $T -Server 192.168.50.1 -DnsOnly -ErrorAction SilentlyContinue }
function kotet($B) { Get-Volume -DriveLetter $B -ErrorAction SilentlyContinue }
function kik($Ut) { @((Get-Acl $Ut).Access | ForEach-Object { $_.IdentityReference.Value }) }
function jog($Ut, $Ki) { "$(((Get-Acl $Ut).Access | Where-Object { $_.IdentityReference.Value -eq $Ki }).FileSystemRights)" }
function honnan($Szabaly) { "$(($Szabaly | Get-NetFirewallAddressFilter).RemoteAddress)" }
function regi($Gpo, $Kulcs, $Nev) { "$((Get-GPRegistryValue -Name $Gpo -Key "HKCU\$Kulcs" -ValueName $Nev).Value)".Trim([char]0) }
p '1/B: legmagasabb működési szint' { "$((Get-ADForest).ForestMode)" -like '*2025*' }
p '1/C: a kliens a Gepek OU-ban' { (Get-ADComputer 'KLIENS-01').DistinguishedName -eq "CN=KLIENS-01,OU=Gepek,OU=Ceg,$DN" }
p '2: OU/csoport forma (IT/G_Informatika)' { (Get-ADGroup G_Informatika).DistinguishedName -eq "CN=G_Informatika,OU=IT,OU=Ceg,$DN" }
p '2: tag nélküli OU a csoportjával' { [bool](Get-ADGroup G_Gepek) -and [bool](Get-ADOrganizationalUnit "OU=Gepek,OU=Ceg,$DN") }
p '2: teljes név: Kiss a vezetéknév, Anna a keresztnév' { $u = f kiss.anna; $u.DisplayName -eq 'Kiss Anna' -and $u.Surname -eq 'Kiss' -and $u.GivenName -eq 'Anna' }
p '2: sorszámozott felhasználók (diak01-03)' { (tagja G_Diakok).Count -eq 3 }
p '2: CSV-ből, ékezettel (Kovács Éva, Marketing)' { $u = f kovacs.eva; $u.Surname -eq 'Kovács' -and $u.GivenName -eq 'Éva' -and $u.DistinguishedName -like '*,OU=Marketing,OU=Ceg,*' -and (tagja G_Marketing) -contains 'kovacs.eva' }
p '2: az alap jelszó jó (toth.adam)' { belep 'toth.adam' 'Ceg2026!' }
p '2: eltérő jelszó (kiss.anna)' { belep 'kiss.anna' 'Titok2026!' }
p '2: plusz csoport, másik csoport tagjaival együtt' { $t = tagja G_Vezetok; $t -contains 'kiss.anna' -and $t -contains 'szabo.eva' -and $t -contains 'varga.peter' }
p '2: a jelszó nem jár le (nagy.bela)' { (f nagy.bela).PasswordNeverExpires }
p '2: nem változtathat jelszót (nagy.bela)' { (f nagy.bela).CannotChangePassword }
p '2: tartományi rendszergazda (toth.adam)' { (tagja 'Domain Admins') -contains 'toth.adam' }
p '2: csak a KLIENS-01 gépre léphet (nagy.bela)' { (f nagy.bela).LogonWorkstations -eq 'KLIENS-01' }
p '2: a fiók 2027-06-30 végéig él (szabo.eva)' { (f szabo.eva).AccountExpirationDate -eq [datetime]'2027-07-01' }
p '2: letiltott fiók (diak03)' { -not (f diak03).Enabled }
p '2: első belépéskor jelszócsere (diak01)' { (f diak01).pwdLastSet -eq 0 }
p '2: AD lomtár' { @((Get-ADOptionalFeature 'Recycle Bin Feature').EnabledScopes).Count -gt 0 }
$H = Get-ADDefaultDomainPasswordPolicy
p '3: jelszó: 8 karakter, összetett, 5 előzmény, 60 nap' { $H.MinPasswordLength -eq 8 -and $H.ComplexityEnabled -and $H.PasswordHistoryCount -eq 5 -and $H.MaxPasswordAge.Days -eq 60 }
p '3: zárolás: 3 hiba, 30 perc' { $H.LockoutThreshold -eq 3 -and $H.LockoutDuration.TotalMinutes -eq 30 }
p '3: PSO: a csoportnak 12 karakter (toth.adam)' { (Get-ADUserResultantPasswordPolicy toth.adam).MinPasswordLength -eq 12 }
p '3: belépési idő: hétköznap 8-16 (szabo.eva)' { ((f szabo.eva).logonHours -join ',') -eq '0,0,0,128,127,0,128,127,0,128,127,0,128,127,0,128,127,0,0,0,0' }
p '3: belépési idő: minden nap 6-22 (nagy.bela)' { (((f nagy.bela).logonHours | ForEach-Object { [Convert]::ToString($_, 2).Replace('0', '').Length }) | Measure-Object -Sum).Sum -eq 112 }
p '3: a két GPO a HR-re kötve' { $l = @((Get-GPInheritance -Target "OU=HR,OU=Ceg,$DN").GpoLinks | ForEach-Object DisplayName); $l -contains 'HR_Bongeszes' -and $l -contains 'HR_Korlat' }
p '3: Edge tiltólista' { (regi HR_Bongeszes 'Software\Policies\Microsoft\Edge\URLBlocklist' 1) -eq 'facebook.com' -and (regi HR_Bongeszes 'Software\Policies\Microsoft\Edge\URLBlocklist' 2) -eq 'youtube.com' }
p '3: tiltások: Vezérlőpult, Futtatás, parancssor, regedit, Feladatkezelő, USB' {
    $E = 'Software\Microsoft\Windows\CurrentVersion\Policies'; $W = 'Software\Policies\Microsoft\Windows'
    ((regi HR_Korlat "$E\Explorer" NoControlPanel), (regi HR_Korlat "$E\Explorer" NoRun), (regi HR_Korlat "$W\System" DisableCMD), (regi HR_Korlat "$E\System" DisableRegistryTools), (regi HR_Korlat "$E\System" DisableTaskMgr), (regi HR_Korlat "$W\RemovableStorageDevices" Deny_All) -join '') -eq '112111' }
p '3: tűzfal-GPO: mindhárom profil be, a tartományra kötve' { @(Get-NetFirewallProfile -PolicyStore 'ceg.local\Tuzfal_Be' | Where-Object { "$($_.Enabled)" -eq 'True' }).Count -eq 3 -and @((Get-GPInheritance -Target $DN).GpoLinks | ForEach-Object DisplayName) -contains 'Tuzfal_Be' }
p '4: G: Mentes, a teljes 30 GB' { (kotet G).FileSystemLabel -eq 'Mentes' -and (kotet G).Size -gt 29GB }
p '4: MBR: egy elsődleges, két logikai (L, M, N)' { (kotet L).FileSystemLabel -eq 'Data1' -and (kotet M).FileSystemLabel -eq 'Data3' -and (kotet N).FileSystemLabel -eq 'Data2' -and "$((Get-Partition -DriveLetter M | Get-Disk).PartitionStyle)" -eq 'MBR' }
p '4: a kiterjesztett partíció 9 GB' { [math]::Round((Get-Partition -DiskNumber (Get-Partition -DriveLetter L).DiskNumber | Where-Object Type -like '*Extended*').Size / 1GB) -eq 9 }
p '5: RAID 10: csíkozott tükör, rendben' { $v = Get-VirtualDisk -FriendlyName RAID10; "$($v.ResiliencySettingName)" -eq 'Mirror' -and $v.NumberOfColumns -eq 2 -and "$($v.HealthStatus)" -eq 'Healthy' -and (kotet R).FileSystemLabel -eq 'RAID10' }
p '6: csíkozott kötet két 1 GB-osból (W: 2 GB)' { (kotet W).FileSystemLabel -eq 'WEB' -and (kotet W).Size -gt 1.9GB }
p '6: tükrözött kötet két 2 GB-osból (T: 2 GB)' { (kotet T).FileSystemLabel -eq 'TUKOR' -and (kotet T).Size -gt 1.9GB -and (kotet T).Size -lt 2.1GB }
p '6: bővítés: F: 5 GB-ból 20 GB' { (kotet F).FileSystemLabel -eq 'Adat' -and (kotet F).Size -gt 19GB }
p '7: öröklődés ki, a Users nincs benne' { (Get-Acl F:\Ceg\HR).AreAccessRulesProtected -and -not ((kik F:\Ceg\HR) -match 'Users') }
p '7: jogok: G_HR módosít, G_Penzugy olvas' { (jog F:\Ceg\HR 'CEG\G_HR') -match 'Modify' -and (jog F:\Ceg\HR 'CEG\G_Penzugy') -match 'ReadAndExecute' }
p '7: teljes hozzáférés, megosztás nélkül (Belso)' { (jog F:\Ceg\Belso 'CEG\G_Vezetok') -match 'FullControl' -and -not (Get-SmbShare | Where-Object Path -eq 'F:\Ceg\Belso') }
p '7: rejtett megosztás (Penzugy$)' { (Get-SmbShare -Name 'Penzugy$').Path -eq 'F:\Ceg\Penzugy' }
p '7: megosztási jog: Everyone Full' { $x = Get-SmbShareAccess -Name Kozos; $x.AccountName -eq 'Everyone' -and "$($x.AccessRight)" -eq 'Full' }
p '7: tesztfájlok' { @(Get-ChildItem F:\Ceg\Kozos\adat_*.txt).Count -eq 3 }
p '7: csak azt látja, amihez joga van' { "$((Get-SmbShare -Name Kozos).FolderEnumerationMode)" -eq 'AccessBased' }
p '7: fájlszűrés: mp3 nem menthető, txt igen' { [IO.File]::WriteAllText('F:\Ceg\Kozos\x.txt', 'x'); Remove-Item F:\Ceg\Kozos\x.txt; try { [IO.File]::WriteAllText('F:\Ceg\Kozos\x.mp3', 'x'); $false } catch { $true } }
p '7: kemény kvóta: 500 MB' { $q = Get-FsrmQuota -Path F:\Ceg\Penzugy; $q.Size -eq 500MB -and -not $q.SoftLimit }
p '7: puha kvóta: 300 MB' { $q = Get-FsrmQuota -Path F:\Ceg\HR; $q.Size -eq 300MB -and $q.SoftLimit }
p '7: lemezkvóta felhasználónként (diak01)' { (fsutil quota query F: | Out-String) -match 'diak01' }
p '7: home mappa: csak a gazdája és a rendszergazda' { (kik F:\Homes\kiss.anna) -contains 'CEG\kiss.anna' -and (kik F:\Homes\kiss.anna).Count -eq 3 }
p '7: home mappa a fiókban (H:)' { $u = f kiss.anna; $u.HomeDrive -eq 'H:' -and $u.HomeDirectory -eq '\\CEG-SRV\Homes\kiss.anna' }
p '7: automatikus kvóta a home mappákon (100 MB)' { (Get-FsrmQuota -Path F:\Homes\kiss.anna).Size -eq 100MB }
p '7: bejelentkezési szkript: K: meghajtó, Közös névvel' { $c = Get-Content "$((Get-SmbShare -Name NETLOGON).Path)\meghajto.cmd" -Encoding Oem | Out-String; (f kiss.anna).ScriptPath -eq 'meghajto.cmd' -and $c -like '*net use K: \\CEG-SRV\Kozos*' -and $c -like "*'_LabelFromReg', 'Közös')*" }
p '7: vándorló profil' { (f kiss.anna).ProfilePath -eq '\\CEG-SRV\Profilok\kiss.anna' }
p '7: árnyékmásolat' { (vssadmin list shadows /for=F: | Out-String) -match 'Shadow Copy ID' }
p '7: Set-Acl-lel is' { (Get-Acl F:\Ceg\Acl).AreAccessRulesProtected -and (jog F:\Ceg\Acl 'CEG\G_HR') -match 'Modify' -and (kik F:\Ceg\Acl) -notcontains 'BUILTIN\Users' }
p '8: A és PTR (nyomtato)' { (ns nyomtato.ceg.local A).IPAddress -eq '192.168.50.50' -and (ns 192.168.50.50 PTR).NameHost -eq 'nyomtato.ceg.local' }
p '8: a szerver neve csak a belső címére mutat' { (@((ns ceg-srv.ceg.local A).IPAddress) -join ',') -eq '192.168.50.1' }
p '8: CNAME (www)' { (ns www.ceg.local CNAME).NameHost -eq 'ceg-srv.ceg.local' }
p '8: MX' { $m = ns ceg.local MX | Where-Object { "$($_.Type)" -eq 'MX' }; $m.NameExchange -eq 'posta.ceg.local' -and $m.Preference -eq 10 }
p '8: AAAA (nyomtato)' { (ns nyomtato.ceg.local AAAA).IPAddress -eq 'fd00:50::50' }
p '8: második zóna (portal.intranet.local)' { (ns portal.intranet.local A).IPAddress -eq '192.168.50.52' }
p '8: feltételes továbbító' { "$((Get-DnsServerZone -Name partner.local).ZoneType)" -eq 'Forwarder' }
p '8: két továbbító' { ((Get-DnsServerForwarder).IPAddress.IPAddressToString -join ' ') -eq '8.8.8.8 1.1.1.1' }
p '8: csak a belső címen figyel' { ((Get-DnsServerSetting -All -WarningAction SilentlyContinue).ListeningIPAddress -join ' ') -eq '192.168.50.1' }
p '8: a szerver a saját nevét 127.0.0.1-ről is tudja' { [bool](Resolve-DnsName ceg.local -Type A -Server 127.0.0.1 -DnsOnly -ErrorAction SilentlyContinue) }
p '8: külső név (internet)' { [bool](ns bme.hu A) }
p '9: hatókör: aktív, 255.255.255.0, bérlet 8 óra' { $x = Get-DhcpServerv4Scope -ScopeId $S; "$($x.State)" -eq 'Active' -and "$($x.SubnetMask)" -eq '255.255.255.0' -and $x.LeaseDuration.TotalHours -eq 8 }
p '9: két kizárás' { @(Get-DhcpServerv4ExclusionRange -ScopeId $S).Count -eq 2 }
p '9: átjáró, DNS, tartománynév' { $o = @{}; Get-DhcpServerv4OptionValue -ScopeId $S | ForEach-Object { $o[[int]$_.OptionId] = "$($_.Value)" }; $o[3] -eq '192.168.50.1' -and $o[6] -eq '192.168.50.1' -and $o[15] -eq 'ceg.local' }
p '9: foglalás MAC-címre és "auto" is' { $c = @(Get-DhcpServerv4Reservation -ScopeId $S | ForEach-Object { "$($_.IPAddress)" }); $c -contains '192.168.50.60' -and $c -contains '192.168.50.111' }
p '9: engedélyezve az AD-ben' { @(Get-DhcpServerInDC | ForEach-Object DnsName) -contains 'ceg-srv.ceg.local' }
p '10: NAT aktív, mindkét kártyán továbbít' { (Get-NetNat).Active -and @(Get-NetIPInterface -InterfaceAlias BELSO, KULSO -AddressFamily IPv4 | Where-Object { "$($_.Forwarding)" -eq 'Enabled' }).Count -eq 2 }
p '10: port befelé: 8081 -> 192.168.50.10:80' { $m = Get-NetNatStaticMapping; $m.ExternalPort -eq 8081 -and $m.InternalIPAddress -eq '192.168.50.10' -and $m.InternalPort -eq 80 }
p '11: a webhelyek futnak, a gyári oldal nem' { @(Get-Website | Where-Object { $_.Name -like '*.ceg.local-*' -and $_.State -eq 'Started' }).Count -eq 3 -and (Get-Website | Where-Object Name -eq 'Default Web Site').State -eq 'Stopped' }
p '11: név alapján a jó oldal jön, ékezettel' { $c = New-Object Net.WebClient; $c.Encoding = [Text.Encoding]::UTF8; $c.DownloadString('http://intranet.ceg.local/') -match 'Üdvözöljük a cégnél!' -and $c.DownloadString('http://www.ceg.local:8080/') -match 'Nyilvános oldal' }
p '11: https' { (curl.exe -sk -o NUL -w '%{http_code}' https://bolt.ceg.local/) -eq '200' }
p '11: DNS-rekord a webhelynek' { (ns bolt.ceg.local CNAME).NameHost -eq 'ceg-srv.ceg.local' }
p '11: a szerkesztők írhatják' { (jog C:\inetpub\intranet 'CEG\G_Informatika') -match 'Modify' }
p '11: csak a belső hálóról (a gyári 80-as szabály is)' { (honnan (Get-NetFirewallRule -DisplayName 'Web 8080')) -like '192.168.50.0*' -and (honnan (Get-NetFirewallRule -Name 'IIS-WebServerRole-HTTP-In-TCP')) -like '192.168.50.0*' }
'x' | Out-File C:\SZK-proba\fel.txt -Encoding ascii
p '12: névtelen lista' { (curl.exe -sS --list-only ftp://localhost:2121/ 2>&1 | Out-String) -match 'olvassel.txt' }
p '12: névtelenül csak az Upload mappába lehet tölteni' { curl.exe -sS -T C:\SZK-proba\fel.txt ftp://localhost:2121/Upload/ 2>&1 | Out-Null; curl.exe -sS -T C:\SZK-proba\fel.txt ftp://localhost:2121/ 2>&1 | Out-Null; (Test-Path C:\FTP\pub\Upload\fel.txt) -and -not (Test-Path C:\FTP\pub\fel.txt) }
p '12: a csoport tagja belép és feltölt' { curl.exe -sS -u 'toth.adam:Ceg2026!' -T C:\SZK-proba\fel.txt ftp://localhost:21/ 2>&1 | Out-Null; Test-Path C:\FTP\web\fel.txt }
p '12: aki nem tagja, nem lép be' { (curl.exe -sS -u 'kiss.anna:Titok2026!' --list-only ftp://localhost:21/ 2>&1 | Out-String) -notmatch 'fel.txt' }
p '12: SSL-lel is' { (curl.exe -sS -k --ssl-reqd -u 'toth.adam:Ceg2026!' --list-only ftp://localhost:21/ 2>&1 | Out-String) -match 'fel.txt' }
p '13: a forrás az internetes időszerver' { (w32tm /query /source | Out-String) -match 'pool.ntp.org' }
p '14: távoli asztal be, 3389' { (Get-ItemProperty 'HKLM:\System\CurrentControlSet\Control\Terminal Server').fDenyTSConnections -eq 0 -and [bool](Get-NetTCPConnection -State Listen -LocalPort 3389 -ErrorAction SilentlyContinue) }
p '14: a csoport beléphet távoli asztalon' { @(Get-ADGroupMember 'Remote Desktop Users' | ForEach-Object Name) -contains 'G_Informatika' }
p '14: SSH fut, magától indul' { $v = Get-Service sshd; "$($v.Status)" -eq 'Running' -and "$($v.StartType)" -eq 'Automatic' -and [bool](Get-NetTCPConnection -State Listen -LocalPort 22 -ErrorAction SilentlyContinue) }
p '14: csak a belső hálóról (RDP, WinRM, SSH)' { $r = @(Get-NetFirewallRule -DisplayGroup 'Remote Desktop', 'Windows Remote Management') + @(Get-NetFirewallRule -DisplayName 'SSH 22') + @(Get-NetFirewallRule -Name 'OpenSSH-Server*' -ErrorAction SilentlyContinue); -not ($r | Where-Object { (honnan $_) -notlike '192.168.50.0*' }) }
p '15: a saját szabályok' { @(Get-NetFirewallRule -DisplayName 'Vizsga *').Count -eq 5 }
p '15: a nyilvános profil minden bejövőt tilt' { "$((Get-NetFirewallProfile -Profile Public).DefaultInboundAction)" -eq 'Block' }
p '15: pinget más szabály nem enged' { -not (Get-NetFirewallPortFilter -Protocol ICMPv4 | Where-Object { "$($_.IcmpType)" -match '^(8|Any)' } | Get-NetFirewallRule | Where-Object { "$($_.Direction)" -eq 'Inbound' -and "$($_.Enabled)" -eq 'True' -and "$($_.Action)" -eq 'Allow' -and $_.DisplayName -notlike 'Vizsga*' }) }
p '15: kimenő port tiltva' { $r = Get-NetFirewallRule -DisplayName 'Vizsga ki 25/tcp'; "$($r.Direction)" -eq 'Outbound' -and "$($r.Action)" -eq 'Block' }
p '16: a mentés sikeres' { (Get-WBSummary).LastBackupResultHR -eq 0 -and (Test-Path 'G:\WindowsImageBackup\CEG-SRV') }
p '16: minden nap 21:30' { @(Get-WBSchedule -Policy (Get-WBPolicy) | ForEach-Object { $_.ToString('HH:mm') }) -contains '21:30' }
p '17: az ütemezett feladat hiba nélkül lefutott' { (Get-ScheduledTaskInfo -TaskName NapiRiport).LastTaskResult -eq 0 }
p '17: három időzítő: hétfő+péntek, induláskor, belépéskor' { @((Get-ScheduledTask -TaskName NapiRiport).Triggers).Count -eq 3 }
p '17: négy riportfájl, ékezetes névvel is jó' { @(Get-ChildItem C:\Riportok).Count -eq 4 -and @(Import-Csv C:\Riportok\aktiv_felhasznalok.csv -Encoding UTF8 | ForEach-Object Name) -contains 'Kovács Éva' }
p '18: a függvény új ablakból is fut' { $k = powershell.exe -NoProfile -ExecutionPolicy Bypass -Command Get-SzerverAllapot | Out-String; $k -match 'CPU terheles: \d+' -and $k -match 'NTDS' -and $k -match 'FIGYELEM' }
p '7: jogpróba tartományi felhasználók nevében' { $t = @(Import-Csv C:\jogteszt.csv -Delimiter ';' | ForEach-Object { "$($_.Nev)/$($_.Megosztas)/$($_.Olvas)/$($_.Ir)" }); $t -contains 'kiss.anna/Acl/nem/nem' -and $t -contains 'toth.adam/Acl/igen/igen' }
p '23: rendszerinformáció: szöveg, CSV, weboldal' { $t = Import-Csv C:\Riport\rendszerinfo.csv -Delimiter ';' -Encoding UTF8; ($t | Where-Object Nev -eq 'Gepnev').Ertek -eq 'CEG-SRV' -and @($t | Where-Object Nev -eq 'FIGYELEM').Count -ge 1 -and (Get-Content C:\Riport\rendszerinfo.txt | Out-String) -match 'Szerepkorok' -and (Get-Content C:\Riport\rendszerinfo.html | Out-String) -match '<table>' }
'@
$SZKRIPT['93_kliens'] = @'
function p($Mit, [scriptblock]$B) { try { $r = & $B; if ($r) { "OK    $Mit" } else { "HIBA  $Mit" } } catch { "HIBA  $Mit  -> $($_.Exception.Message)" } }
$IS = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
p '1 (kliens): kártya átnevezve, IPv6 kikapcsolva' { -not (Get-NetAdapterBinding -Name Halo -ComponentID ms_tcpip6).Enabled }
p '1 (kliens): fix címről DHCP-re váltott' { "$((Get-NetIPInterface -InterfaceAlias Halo -AddressFamily IPv4).Dhcp)" -eq 'Enabled' }
p '1 (kliens): egy átjáró maradt' { @(Get-NetRoute -DestinationPrefix '0.0.0.0/0').Count -eq 1 }
p '9 (kliens): a foglalt címet kapta: 192.168.50.111' { (Get-NetIPAddress -InterfaceAlias Halo -AddressFamily IPv4).IPAddress -eq '192.168.50.111' }
p '9 (kliens): a DNS a DHCP-től' { (Get-DnsClientServerAddress -InterfaceAlias Halo -AddressFamily IPv4).ServerAddresses -eq '192.168.50.1' }
p '3 (kliens): a tűzfal-GPO megérkezett' { gpupdate /force /target:computer | Out-Null; (gpresult /r /scope computer | Out-String) -match 'Tuzfal_Be' }
p '19/B: szkriptházirend: RemoteSigned' { "$(Get-ExecutionPolicy -Scope LocalMachine)" -eq 'RemoteSigned' }
p '19/B: proxy a felhasználónak, kivétellel' { $IS.ProxyEnable -eq 1 -and $IS.ProxyServer -eq '192.168.50.250:8080' -and $IS.ProxyOverride -eq '*.ceg.local;<local>' }
p '19/B: proxy a rendszernek is' { (netsh winhttp show proxy | Out-String) -match '192\.168\.50\.250:8080' }
p '19/B: nyilvános profil: bejövő tiltva' { "$((Get-NetFirewallProfile -Profile Public).DefaultInboundAction)" -eq 'Block' }
p '19/B: folyamatlista a megosztáson' { (Get-Item '\\ceg-srv\Kozos\kliens_folyamatok.txt').Length -gt 0 }
p '19/B: távoli asztal a tartományi felhasználóknak' { @(Get-LocalGroupMember -Group 'Remote Desktop Users' | ForEach-Object Name) -contains 'CEG\Domain Users' }
p '20: a lekérdezés eredménye fájlban' { (Get-Content C:\szerver_jelentes.txt -Encoding UTF8 | Out-String) -match 'NTDS' }
'@
$SZKRIPT['94_kliens_vege'] = @'
function p($Mit, [scriptblock]$B) { try { $r = & $B; if ($r) { "OK    $Mit" } else { "HIBA  $Mit" } } catch { "HIBA  $Mit  -> $($_.Exception.Message)" } }
p '13 (kliens): a forrás a szerver' { (w32tm /query /source | Out-String) -match '192\.168\.50\.1' }
p '15 (kliens): ping tiltva' { "$((Get-NetFirewallRule -DisplayName 'Vizsga ping tiltva').Action)" -eq 'Block' }
p '19/B: a proxy visszavonva' { (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings').ProxyEnable -eq 0 -and (netsh winhttp show proxy | Out-String) -match 'Direct access' }
'@
$SZKRIPT['95_rras_kliens'] = @'
Start-Sleep 20
if (Test-Connection 8.8.8.8 -Count 2 -Quiet) { 'OK    10 (RRAS): a kliensnek van internete' } else { 'HIBA  10 (RRAS): a kliensnek nincs internete' }
'@
$SZKRIPT['95_rras_szerver'] = @'
function p($Mit, [scriptblock]$B) { try { $r = & $B; if ($r) { "OK    $Mit" } else { "HIBA  $Mit" } } catch { "HIBA  $Mit  -> $($_.Exception.Message)" } }
p '10 (RRAS): a szolgáltatás fut' { "$((Get-Service RemoteAccess).Status)" -eq 'Running' }
p '10 (RRAS): NAT mindkét kártyán' { $k = netsh routing ip nat show interface | Out-String; $k -match 'KULSO' -and $k -match 'BELSO' }
p '10 (RRAS): port befelé: 8081' { (netsh routing dump | Out-String) -match '8081' }
p '10 (RRAS): másodszorra sem duplázza a porttovábbítást' { @(netsh routing dump | Select-String 'add portmapping').Count -eq 1 }
'@
$SZKRIPT['96_smb'] = @'
# melyik néven lehet a szerverről a saját megosztását más felhasználóként megnyitni (a 7. blokk jogpróbájához)
$ipk = @((Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -ne '127.0.0.1').IPAddress)
foreach ($c in @('localhost', $env:COMPUTERNAME, "$env:COMPUTERNAME.$env:USERDNSDOMAIN", '127.0.0.1', '127.0.0.2') + $ipk) {
    foreach ($fj in 'toth.adam:Ceg2026!', 'kiss.anna:Titok2026!') {
        $f, $j = $fj -split ':'
        $ki = net use "\\$c\IPC$" "/user:CEG\$f" $j 2>&1 | Out-String
        $r = if (-not $LASTEXITCODE) { 'sikerult' } else { @(($ki -split '\r?\n') | Where-Object { $_.Trim() })[0] }
        $l = if ($r -eq 'sikerult') { try { "$(@(Get-ChildItem "\\$c\Kozos" -ErrorAction Stop).Count) fajl" } catch { "$_" } } else { '-' }
        "SMB $c | $f | $r | Kozos: $l"
        net use "\\$c\Kozos" /delete /y 2>&1 | Out-Null; net use "\\$c\IPC$" /delete /y 2>&1 | Out-Null
    }
}
'@
$SZKRIPT['97_elo'] = @'
New-Item -ItemType Directory G:\Zip -Force | Out-Null
Set-Content G:\Zip\regi.zip 'x'; (Get-Item G:\Zip\regi.zip).LastWriteTime = (Get-Date).AddDays(-20)
'elokeszitve: 20 napos regi.zip'
Remove-Item C:\Vissza -Recurse -Force -ErrorAction SilentlyContinue
'@
$SZKRIPT['97_tomorites'] = @'
function p($Mit, [scriptblock]$B) { try { $r = & $B; if ($r) { "OK    $Mit" } else { "HIBA  $Mit" } } catch { "HIBA  $Mit  -> $($_.Exception.Message)" } }
Add-Type -AssemblyName System.IO.Compression.FileSystem
function zip($F) { $z = [IO.Compression.ZipFile]::OpenRead($F); @($z.Entries | ForEach-Object { $_.FullName -replace '\\', '/' }); $z.Dispose() }
$D = Get-Date -Format 'yyyy-MM-dd'; $DB = @(Get-ChildItem F:\Ceg\Kozos -Filter *.txt).Count
p '16/B: zip a mappa nevével és a dátummal' { @(zip "G:\Zip\Kozos_$D.zip" | Where-Object { $_ -like 'Kozos/*.txt' }).Count -ge 3 }
p '16/B: dátum nélkül' { @(zip 'G:\Zip\HR.zip').Count -ge 1 }
p '16/B: megadott név, két mappa, csak txt' { $l = @(zip "G:\Zip\ceg_$D.zip"); ($l -like 'Kozos/*.txt') -and ($l -like 'HR/*.txt') -and -not ($l | Where-Object { $_ -notlike '*.txt' -and $_ -notlike '*/' }) }
p '16/B: link a legfrissebb zipre' { (Get-Item G:\Zip\legutobbi.zip).LinkType -eq 'SymbolicLink' -and "$((Get-Item G:\Zip\legutobbi.zip).Target)" -like "*ceg_$D.zip" }
p '16/B: a 14 napnál régebbi zip törölve' { -not (Test-Path G:\Zip\regi.zip) }
p '16/B: kicsomagolva' { @(Get-ChildItem C:\Vissza\Kozos -Filter *.txt).Count -ge 3 }
p '16/B: az ütemezett futás is sikeres' {
    Remove-Item "G:\Zip\ceg_$D.zip"; Start-ScheduledTask -TaskName Tomorites; Start-Sleep 3
    for ($i = 0; $i -lt 30 -and (Get-ScheduledTask -TaskName Tomorites).State -eq 'Running'; $i++) { Start-Sleep 2 }
    (Get-ScheduledTaskInfo -TaskName Tomorites).LastTaskResult -eq 0 -and (Test-Path "G:\Zip\ceg_$D.zip") }
p '16/B: minden nap 18:00' { "$((Get-ScheduledTask -TaskName Tomorites).Triggers[0].StartBoundary)" -like '*T18:00*' }
p '16/C: hard link: egy fájl, két név' { Set-Content F:\Ceg\Kozos\szabaly.txt "proba $D"; (Get-Content F:\Ceg\HR\szabaly.txt) -eq "proba $D" -and @(fsutil hardlink list F:\Ceg\Kozos\szabaly.txt).Count -eq 2 }
p '16/C: szimbolikus link mappára' { $l = Get-Item C:\Kozos; $l.LinkType -eq 'SymbolicLink' -and "$($l.Target)" -eq 'F:\Ceg\Kozos' -and (Test-Path C:\Kozos\szabaly.txt) }
p '16/C: szimbolikus link fájlra' { (Get-Content C:\Linkek\szabaly.txt) -eq "proba $D" }
p '16/C: parancsikon' { (New-Object -ComObject WScript.Shell).CreateShortcut('C:\Users\Public\Desktop\Kozos.lnk').TargetPath -eq 'F:\Ceg\Kozos' }
p '16/C: másodszorra sem törölt semmit' { $DB -ge 3 -and (Test-Path F:\Ceg\HR) }
'@

# ---------- segédek
$EREDMENY = New-Object System.Collections.ArrayList; $PROBAK = New-Object System.Collections.ArrayList; $KEZDET = Get-Date
function belepo($Nev, $Jelszo = $JSZ) { New-Object System.Management.Automation.PSCredential($Nev, (ConvertTo-SecureString $Jelszo -AsPlainText -Force)) }
$BELEPO = @{ $SRV = (belepo 'Administrator'); $KL = (belepo $KliensNev $KliensJelszo) }
function ki($Szoveg, $Szin = 'Gray') { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $Szoveg" -ForegroundColor $Szin }
function indit($Gep, [string]$Kod, $Ertekek) {      # külön szálon indul: ha a virtuális gép lefagy, a próba akkor sem áll meg
    $p = [PowerShell]::Create()
    [void]$p.AddScript('param($G, $B, $K, $E) $ProgressPreference = "SilentlyContinue"; Invoke-Command -VMName $G -Credential $B -ScriptBlock ([scriptblock]::Create($K)) -ArgumentList $E -ErrorAction Stop')
    [void]$p.AddArgument($Gep).AddArgument($BELEPO[$Gep]).AddArgument($Kod).AddArgument($Ertekek)
    [pscustomobject]@{ P = $p; A = $p.BeginInvoke() }
}
function eredmeny_($F) { try { $F.P.EndInvoke($F.A) } catch { $x = $_.Exception; while ($x.InnerException) { $x = $x.InnerException }; throw $x.Message } finally { $F.P.Dispose() } }
function bent($Gep, [scriptblock]$Kod, $Ertekek = @(), [int]$Mp = 120) {      # rövid parancs a virtuális gépben; ha nem válaszol, hibát dob, és a beragadt szálat otthagyja
    $f = indit $Gep "$Kod" @($Ertekek)
    if (-not $f.A.AsyncWaitHandle.WaitOne($Mp * 1000)) { throw "nem valaszolt $Mp masodpercen belul" }
    eredmeny_ $f
}
function ujraindit($Gep) {                         # lefagyott virtuális gép: ki, majd be (ez sem várhat örökké)
    ki "A(z) $Gep nem valaszol, ujrainditom..." Yellow
    $f = [PowerShell]::Create(); [void]$f.AddScript('param($G) Stop-VM -Name $G -TurnOff -Force; Start-Sleep 5; Start-VM -Name $G').AddArgument($Gep); $a = $f.BeginInvoke()
    [void]$a.AsyncWaitHandle.WaitOne(90000); Start-Sleep 30
}
function bootido($Gep) { try { (Get-Date).AddSeconds(-1 * [double](bent $Gep { [Environment]::TickCount / 1000 })) } catch { $null } }
function varj($Gep, [int]$Perc = 15) {             # megvárja, hogy a gép válaszoljon; ha a belépés rossz, nem vár tovább (és nem zároltatja ki a fiókot)
    $vege = (Get-Date).AddMinutes($Perc); $rossz = 0
    while ((Get-Date) -lt $vege) {
        try { if (bent $Gep { 1 } @() 60) { return $true } }
        catch {
            if ("$_" -match 'credential is invalid|hitelesít') {
                $rossz++
                if ($rossz -ge 5) { ki "A(z) $Gep elindult, de ezt a belepest nem fogadja el: $($BELEPO[$Gep].UserName) / $(if ($Gep -eq $KL) { $KliensJelszo } else { $JSZ })" Red; return $false }
                Start-Sleep 20
            }
        }
        Start-Sleep 5
    }
    $false
}
function ujra($Gep, $Elozo, [int]$Perc = 20) {     # megvárja, hogy a gép újrainduljon
    $vege = (Get-Date).AddMinutes($Perc)
    $fagy = (Get-Date).AddMinutes(8); $volt = $false
    while ((Get-Date) -lt $vege) {
        Start-Sleep 5; $b = bootido $Gep; if ($b -and (-not $Elozo -or $b -gt $Elozo.AddSeconds(20))) { return $true }
        if (-not $volt -and (Get-Date) -gt $fagy) { $volt = $true; ujraindit $Gep }
    }
    $false
}
function tartomanyra_var([int]$Perc = 20) {        # megvárja, hogy a tartományvezérlő minden szolgáltatása fusson
    $vege = (Get-Date).AddMinutes($Perc)
    while ((Get-Date) -lt $vege) {
        try { if (bent $SRV { (@(Get-Service ADWS, DNS, Kdc, Netlogon | Where-Object Status -eq 'Running').Count -eq 4) -and [bool](Get-SmbShare NETLOGON -ErrorAction Stop) -and [bool](Get-ADDomain -ErrorAction Stop) }) { return $true } } catch { }
        Start-Sleep 10
    }
    $false
}
$BENT_FUT = {                                      # ez fut a virtuális gépben: fájlba írja a szkriptet, lefuttatja, soronként naplózza (a nevek __-sal: ne ütközzenek a sablonok változóival)
    param($__nk, $__sz)
    $ProgressPreference = 'SilentlyContinue'
    $__d = 'C:\SZK-proba'; New-Item -ItemType Directory -Path $__d -Force | Out-Null; Set-Location $__d
    Set-ExecutionPolicy Bypass -Scope Process -Force
    for ($__i = 0; $__i -lt @($__nk).Count; $__i++) {
        $__n = @($__nk)[$__i]; Remove-Item "$__d\$__n.*" -Force -ErrorAction SilentlyContinue
        @($__sz)[$__i] | Out-File "$__d\$__n.ps1" -Encoding UTF8
        $__t = Get-Date
        try {
            & "$__d\$__n.ps1" *>&1 | ForEach-Object {
                if ($_ -is [System.Management.Automation.ErrorRecord]) { [IO.File]::AppendAllText("$__d\$__n.err", "$($_.InvocationInfo.ScriptLineNumber). sor: $_ | $("$($_.InvocationInfo.Line)".Trim())`r`n") }
                $_
            } | Out-String -Stream -Width 200 | ForEach-Object { [IO.File]::AppendAllText("$__d\$__n.log", "$_`r`n") }
        } catch { [IO.File]::AppendAllText("$__d\$__n.log", "HIBA: megallt a $($_.InvocationInfo.ScriptLineNumber). sornal: $_`r`n") }
        [IO.File]::AppendAllText("$__d\$__n.kesz", "$([int]((Get-Date) - $__t).TotalSeconds)")
    }
}
$BENT_OLVAS = { param($N) foreach ($v in 'log', 'err', 'kesz') { if (Test-Path "C:\SZK-proba\$N.$v") { [IO.File]::ReadAllText("C:\SZK-proba\$N.$v") } else { '' } } }
function futtat($Gep, $Nevek, [int]$Perc = 15, [switch]$Ujraindul, $Utana = $null) {
    # egy vagy több szkript egy munkamenetben; $Utana: az újraindulás utáni belépő (a tartományba lépés miatt)
    if ($script:Innen) { if (@($Nevek) -contains $script:Innen) { $script:Innen = '' } else { return } }
    $kez = Get-Date; $megj = ''; $kesz = $false; $boot = if ($Ujraindul) { bootido $Gep } else { $null }
    $ki_ = if ($Gep -eq $SRV) { 'SZERVER' } else { 'KLIENS ' }
    $f = indit $Gep "$BENT_FUT" @(@($Nevek), @(@($Nevek) | ForEach-Object { $SZKRIPT[$_] }))
    $vege = $kez.AddMinutes($Perc); $k = 0
    while ((Get-Date) -lt $vege) {
        if ($f.A.AsyncWaitHandle.WaitOne(700)) { $kesz = $true; break }
        $k++                                       # újraindulós szkriptnél a megszakadt kapcsolat is a vége
        if ($Ujraindul -and $k -gt 60 -and $k % 15 -eq 0) { $b = bootido $Gep; if ($b -and $boot -and $b -gt $boot.AddSeconds(20)) { break } }
    }
    if ($kesz) { try { $null = eredmeny_ $f } catch { if (-not $Ujraindul) { $megj = "MEGSZAKADT: $_" } } }
    elseif ((Get-Date) -ge $vege) { $megj = "IDOTULLEPES ($Perc perc)" }
    if ($Ujraindul) {                              # ha a szkript hibával megállt, nem lesz újraindulás: ne várjunk rá
        $elakadt = $false; if ($kesz) { try { $elakadt = "$(@(bent $Gep $BENT_OLVAS @(@($Nevek)[0]) 40)[0])" -match '(?m)^HIBA:' } catch { } }
        if (-not $elakadt) { if ($Utana) { $BELEPO[$Gep] = $Utana }; if (-not (ujra $Gep $boot)) { $megj += ' NEM INDULT UJRA' } }
    }
    foreach ($n in @($Nevek)) {
        $log, $err, $mp = '', '', ''
        foreach ($p in 1..6) { try { $log, $err, $mp = @(bent $Gep $BENT_OLVAS $n); break } catch { Start-Sleep 5 } }
        $hibak = @("$err" -split '\r?\n' | Where-Object { $_ }) + @("$log" -split '\r?\n' | Where-Object { $_ -match '^HIBA:' })
        if (-not $mp -and -not $Ujraindul -and -not $megj) { $megj = 'NEM FUTOTT VEGIG' }
        if (-not $log -and -not $err) { $megj += ' NINCS NAPLO' }
        foreach ($s in "$log" -split '\r?\n' | Where-Object { $_ -match '^(OK|HIBA)  ' }) { [void]$PROBAK.Add($s) }
        $jo = -not $hibak.Count -and -not $megj
        [void]$EREDMENY.Add([pscustomobject]@{ Gep = $ki_.Trim(); Nev = $n; Mp = $(if ($mp) { [int]$mp } else { [int]((Get-Date) - $kez).TotalSeconds }); Jo = $jo; Hibak = $hibak; Megj = $megj.Trim(); Naplo = "$log" })
        ki ("$ki_ {0,-26} {1}" -f $n, $(if ($jo) { 'OK' } else { "HIBA ($($hibak.Count)) $megj" })) $(if ($jo) { 'Green' } else { 'Red' })
    }
    ment
}
function ment {                                    # az eredmény fájlba (minden lépés után, hogy megszakadás esetén is meglegyen)
    $rossz = @($EREDMENY | Where-Object { -not $_.Jo }); $ph = @($PROBAK | Where-Object { $_ -like 'HIBA*' })
    $s = @("POWERSHELL-SABLONOK PROBAJA - $(Get-Date -Format 'yyyy-MM-dd HH:mm') - $([int]((Get-Date) - $KEZDET).TotalMinutes) perc - $VERZIO", "gazdagep: $([Environment]::OSVersion.Version) PS $($PSVersionTable.PSVersion)", $GEPINFO, '',
        "BLOKKOK: $($EREDMENY.Count) futott, ebbol hibas: $($rossz.Count)", "PROBAK:  $(@($PROBAK | Where-Object { $_ -like 'OK*' }).Count) OK, $($ph.Count) HIBA", '', '===== HIBAS PROBAK') + $ph + '', '===== HIBAS BLOKKOK'
    foreach ($e in $rossz) { $s += "--- $($e.Gep) $($e.Nev) $($e.Megj)"; $s += $e.Hibak }
    $s += '', '===== MINDEN BLOKK'; $s += $EREDMENY | ForEach-Object { '{0,-8} {1,-26} {2,5} mp  {3}' -f $_.Gep, $_.Nev, $_.Mp, $(if ($_.Jo) { 'OK' } else { 'HIBA' }) }
    $s += '', '===== MINDEN PROBA'; $s += $PROBAK
    foreach ($e in $EREDMENY) { $s += '', "################ $($e.Gep) $($e.Nev)", $e.Naplo.TrimEnd(); if ($e.Hibak.Count) { $s += '   ---- hibak'; $s += $e.Hibak } }
    $s | Out-File $FAJL -Encoding UTF8
}
function osszegzes {                               # a végeredmény a képernyőre, és az eredményfájl megmutatása
    ment
    $rossz = @($EREDMENY | Where-Object { -not $_.Jo }); $ph = @($PROBAK | Where-Object { $_ -like 'HIBA*' })
    Write-Host ''
    ki "KESZ, $([int]((Get-Date) - $KEZDET).TotalMinutes) perc alatt. Blokkok: $($EREDMENY.Count), hibas: $($rossz.Count). Probak: $(@($PROBAK | Where-Object { $_ -like 'OK*' }).Count) OK, $($ph.Count) HIBA." Cyan
    $ph | ForEach-Object { Write-Host "   $_" -ForegroundColor Red }
    Write-Host ''
    Write-Host "   Ezt a fajlt huzd be a chatbe:  $FAJL" -ForegroundColor Yellow
    explorer.exe "/select,$FAJL"
}
$GEPINFO = ''; $VERZIO = '2026-12-30 / 10'

# ---------- előfeltételek
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { ki 'Rendszergazdai PowerShell kell (Start gomb, jobb klikk, Terminal (Admin)).' Red; return }
foreach ($g in $SRV, $KL) { if (-not (Get-VMSnapshot -VMName $g -Name 'szuz' -ErrorAction SilentlyContinue)) { ki "Nincs $g nevu gep, vagy nincs 'szuz' ellenorzopontja." Red; return } }
foreach ($s in $SW, 'Default Switch') { if (-not (Get-VMSwitch -Name $s -ErrorAction SilentlyContinue)) { ki "Nincs '$s' nevu virtualis kapcsolo." Red; return } }
$SZABAD = [math]::Round((Get-PSDrive ($ROOT.Substring(0, 1))).Free / 1GB)
if ($SZABAD -lt 20) { ki "Csak $SZABAD GB szabad hely van a lemezen, legalabb 20 kell." Red; return }

# ---------- folytatás vagy javítás utáni kör: a gépek mostani állapotában, visszaállítás nélkül
if ($Csak -or $Innen) {
    if ($Innen -and -not $SZKRIPT.Contains($Innen)) { ki "Nincs ilyen blokk: $Innen" Red; return }
    $FAJL = "$ROOT\proba-eredmeny-$(if ($Innen) { 'folytatas' } else { 'javitas' }).txt"
    ki 'Megnezem, hogy valaszolnak-e a gepek (1-5 perc)...'
    foreach ($g in $SRV, $KL) { if ("$((Get-VM -Name $g).State)" -ne 'Running') { Start-VM -Name $g; Start-Sleep 40 } }
    foreach ($g in $SRV, $KL) {
        $helyi = $BELEPO[$g]; $jo = $false; $ujra_ = $false; $kezd = Get-Date
        while (-not $jo -and (Get-Date) -lt $kezd.AddMinutes(20)) {
            foreach ($b in (belepo 'CEG\Administrator'), $helyi) { $BELEPO[$g] = $b; try { if (bent $g { 1 } @() 60) { $jo = $true; break } } catch { } }
            if (-not $jo) { if (-not $ujra_ -and (Get-Date) -gt $kezd.AddMinutes(2)) { $ujra_ = $true; ujraindit $g } else { Start-Sleep 5 } }
        }
        if (-not $jo) { ki "A(z) $g nem valaszol." Red; return }
        ki "${g}: rendben, belepve: $($BELEPO[$g].UserName)"
    }
}
if ($Csak) {
    foreach ($n in @($Csak -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) { if ($SZKRIPT.Contains($n)) { futtat $(if ($n -match '^k|kliens') { $KL } else { $SRV }) $n 40 } else { ki "Nincs ilyen blokk: $n" Red } }
    osszegzes; return
}

# ---------- 0. gépek
if (-not $Innen) {
    ki 'Futo gepek leallitasa, a ket vizsgagep vissza a szuz allapotba...'
    Get-VM | Where-Object State -eq 'Running' | Stop-VM -Force
    Get-VMSnapshot -VMName $SRV, $KL -Name 'szuz' | Restore-VMSnapshot -Confirm:$false
    Get-NetNat | Remove-NetNat -Confirm:$false
    Get-NetIPAddress -InterfaceAlias "vEthernet ($SW)" -AddressFamily IPv4 -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false
    if (Test-Path $LEMEZEK) { Remove-Item "$LEMEZEK\*.vhdx" -Force }
    New-Item -ItemType Directory -Path $LEMEZEK -Force | Out-Null
    foreach ($d in 'A:20', 'B:30', 'C:12', 'R1:10', 'R2:10', 'R3:10', 'R4:10', 'S1:1', 'S2:1', 'T1:2', 'T2:2') {
        $n, $gb = $d -split ':'; New-VHD -Path "$LEMEZEK\$n.vhdx" -SizeBytes ([int]$gb * 1GB) -Dynamic | Out-Null; Add-VMHardDiskDrive -VMName $SRV -Path "$LEMEZEK\$n.vhdx"
    }
    Add-VMNetworkAdapter -VMName $SRV -SwitchName 'Default Switch'
    Start-VM -Name $SRV, $KL
    ki 'Varom, hogy elinduljanak...'
    foreach ($g in $SRV, $KL) { if (-not (varj $g 15)) { ki "A(z) $g nem enged be. Lepj be ra kezzel, es allitsd be a jelszot a szuz ellenorzopontban erre: Password123 (net user NEV Password123)" Red; return } }
    $GEPINFO = @(foreach ($g in $SRV, $KL) { "${g}: " + (bent $g { $w = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent(); "$((Get-CimInstance Win32_OperatingSystem).Caption) $([Environment]::OSVersion.Version), PS $($PSVersionTable.PSVersion), $(whoami), rendszergazda: $($w.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)), $((Get-Culture).Name)" }) }) -join "`r`n"
    ki $GEPINFO
    Start-Sleep 20
}

# ---------- 1. munkacsoport (még nincs tartomány)
futtat $SRV 's01_alap' 10 -Ujraindul
futtat $KL 'k01_alap' 10 -Ujraindul
futtat $SRV 's04_lemez_a'
futtat $SRV 's04_lemez_b'
futtat $SRV 's04_lemez_mbr'
futtat $SRV 's05_raid5'
futtat $SRV '90_raid5'
futtat $SRV 's05_raid10'
futtat $SRV 's06_csikozott_bovit'
futtat $SRV 's06_tukrozott'
futtat $SRV 's02b_helyi'
futtat $SRV 's14_tavoli_mcs'
futtat $SRV 's07_mappak_mcs' 20
futtat $SRV '91_mcs_szerver'
futtat $KL 'k19_mcs', 'k21_mcs'
futtat $KL 'k20_mcs'
futtat $SRV '91_mcs_takarit'

# ---------- 2. tartomány
futtat $SRV 's01b_tartomany' 25 -Ujraindul -Utana (belepo 'CEG\Administrator')
if (-not $Innen -and -not (tartomanyra_var)) { ki 'A tartomany nem allt fel idoben, itt megallok.' Red; ment; ki "Kuldd el ezt a fajlt: $FAJL" Yellow; return }
futtat $SRV 's02_felhasznalok'
futtat $SRV 's03_szabalyok'
futtat $SRV 's07_mappak' 25
futtat $SRV 's07_mappak_acl'
futtat $SRV 's08_dns'
futtat $SRV 's09_dhcp' 20
futtat $SRV 's10_nat' 35
futtat $SRV 's11_web' 25
futtat $SRV 's12_ftp' 20
futtat $SRV 's13_ido'
futtat $SRV 's14_tavoli'
futtat $SRV 's16_mentes' 25
futtat $SRV '97_elo'
futtat $SRV 's16b_tomorites'
futtat $SRV 's16b_alap'
futtat $SRV 's16b_nelkul'
futtat $SRV 's16c_linkek'
futtat $SRV 's17_utemezes'
futtat $SRV 's18_allapot'
futtat $SRV 's15_tuzfal'
futtat $SRV 's22_ellenorzes'
futtat $SRV 's23_rendszerinfo'

# ---------- 3. kliens a tartományban
futtat $KL 'k01_dhcp' 10 -Ujraindul
futtat $SRV 's09_dhcp_auto'
if ($Innen -eq 'k01c_tartomanyba' -and (bent $KL { (Get-CimInstance Win32_ComputerSystem).PartOfDomain })) {
    ki 'KLIENS  mar a tartomanyban van' Green; $Innen = ''; $BELEPO[$KL] = belepo 'CEG\Administrator'
    if (-not (varj $KL 10)) { ki 'A kliensre tartomanyi rendszergazdakent nem lehet belepni.' Red; return }
}
else { futtat $KL 'k01c_tartomanyba' 10 -Ujraindul -Utana (belepo 'CEG\Administrator'); if (-not $Innen) { Start-Sleep 30 } }
futtat $KL 'k19b_beallitasok'
futtat $KL 'k20_tavoli'
futtat $KL 'k21_ellenorzes'
$REGI = $BELEPO[$KL]                               # kiss.anna nevében is, ha engedi
if (-not $Innen) { try {
    $BELEPO[$KL] = New-Object System.Management.Automation.PSCredential('CEG\kiss.anna', (ConvertTo-SecureString 'Titok2026!' -AsPlainText -Force))
    if (bent $KL { whoami }) { bent $KL { $null = New-Item -ItemType Directory C:\SZK-proba -Force -ErrorAction SilentlyContinue }; futtat $KL 'k19_anna', 'k21_anna' }
} catch { ki 'KLIENS  kiss.anna neveben innen nem lehet belepni (ezt kezzel nezzuk meg)' DarkGray } }
$BELEPO[$KL] = $REGI

# ---------- 4. minden, ami újra futtatható, másodszor is
foreach ($n in 's02_felhasznalok', 's03_szabalyok', 's04_lemez_a', 's07_mappak', 's07_mappak_acl', 's08_dns', 's09_dhcp', 's10_nat', 's11_web', 's12_ftp', 's13_ido', 's14_tavoli', 's16b_alap', 's16c_linkek', 's17_utemezes', 's18_allapot', 's15_tuzfal') {
    $SZKRIPT["$n-2"] = $SZKRIPT[$n]; futtat $SRV "$n-2" 25
}
futtat $SRV '96_smb'
futtat $SRV '97_tomorites'
futtat $SRV '92_szerver' 10
futtat $KL '93_kliens' 10
futtat $KL 'k23_rendszerinfo'
futtat $KL 'k13_ido'
futtat $KL 'k15_tuzfal'
futtat $KL 'k19b_proxy_ki'
futtat $KL '94_kliens_vege'

# ---------- 5. a végén az RRAS-os NAT (ez lecseréli az előzőt)
futtat $SRV 's10_rras' 20
$SZKRIPT['s10_rras-2'] = $SZKRIPT['s10_rras']; futtat $SRV 's10_rras-2' 20
futtat $SRV '95_rras_szerver'
futtat $KL '95_rras_kliens'

osszegzes
