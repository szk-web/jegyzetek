# 1_felhasznalok_mappak.ps1 - SZERVER: IP, név | csoportok, felhasználók, mappák, NTFS jogok (1-7. pont)
# Két rész: az 1. rész végén a szerver újraindul.

# ===== 1. rész: IP, privát hálózat, tűzfal, név =====
$Nev    = 'SZERVER'
$IP     = '192.168.10.1'
$Prefix = 24

Set-TimeZone -Id 'Central Europe Standard Time'
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix
Set-NetConnectionProfile -InterfaceAlias $Adapter -NetworkCategory Private
Enable-NetFirewallRule -DisplayGroup 'File and Printer Sharing'
Rename-Computer -NewName $Nev -Force -Restart

# ===== 2. rész: csoportok, felhasználók, mappák, jogok (újraindulás után) =====
$Jelszo = 'Password123'
$Felhasznalok = 'Diak1', 'Diak2', 'Tanar1', 'Tanar2', 'Konyvtaros'
$Gyoker = 'C:\Megosztasok'
$Alap   = 'Administrators:(OI)(CI)F', 'SYSTEM:(OI)(CI)F'

# 1) Csoportok
New-LocalGroup -Name 'Tanarok'
New-LocalGroup -Name 'Tanulok'

# 2) Felhasználók (mindenki a Users csoportban is)
foreach ($f in $Felhasznalok) {
    New-LocalUser -Name $f -Password (ConvertTo-SecureString $Jelszo -AsPlainText -Force) -PasswordNeverExpires
    Add-LocalGroupMember -Group 'Users' -Member $f
}

# 3) Csoporttagság
Add-LocalGroupMember -Group 'Tanulok' -Member 'Diak1', 'Diak2'
Add-LocalGroupMember -Group 'Tanarok' -Member 'Tanar1', 'Tanar2'

# 4) Mappák
foreach ($m in 'Tanaroknak', 'Tanuloknak', 'DKozos') {
    New-Item -ItemType Directory -Path "$Gyoker\$m" -Force
}

# 5-7) NTFS jogok - öröklés ki, rendszergazdák + SYSTEM teljes, M = módosítás (írás, olvasás, listázás)
icacls "$Gyoker\Tanaroknak" /inheritance:r /grant $Alap 'Tanarok:(OI)(CI)M'
icacls "$Gyoker\Tanuloknak" /inheritance:r /grant $Alap 'Tanarok:(OI)(CI)M' 'Tanulok:(OI)(CI)RX'
icacls "$Gyoker\DKozos"     /inheritance:r /grant $Alap 'Tanarok:(OI)(CI)M' 'Tanulok:(OI)(CI)M'

# Ellenőrzés
'Tanarok', 'Tanulok' | ForEach-Object { "$_ : " + ((Get-LocalGroupMember -Group $_).Name -join ', ') }
foreach ($m in Get-ChildItem $Gyoker -Directory) { icacls $m.FullName }
