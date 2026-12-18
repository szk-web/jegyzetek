# 3_mappak_jogok.ps1 - C:\Munka mappák és NTFS jogok (egysoros icacls mappánként)
# Ékezetek vannak benne: futtatás előtt BOM-os átmentés (Get-Content -Encoding UTF8 -Raw | Set-Content -Encoding UTF8)!
# Minden mappán: öröklés ki (/inheritance:r), rendszergazdák + SYSTEM teljes, a többi a feladat szerint.
# Jogok: F = teljes, RX = olvasás. (OI)(CI) = a benne lévő fájlok és mappák is öröklik.

# ===== VÁLTOZÓK =====
$Munka = 'C:\Munka'
$Alap  = 'Administrators:(OI)(CI)F', 'SYSTEM:(OI)(CI)F'
# ====================

New-Item -ItemType Directory -Path $Munka -Force
foreach ($m in 'Gazd', 'IT', 'Term', 'Hasznos', 'Közös', 'Információk') {
    New-Item -ItemType Directory -Path "$Munka\$m" -Force
}

# Gazd: Gazdasági teljes, Foni olvas
icacls "$Munka\Gazd" /inheritance:r /grant $Alap 'Gazdasági:(OI)(CI)F' 'Foni:(OI)(CI)RX'
# IT: csak az IT (és senki más)
icacls "$Munka\IT" /inheritance:r /grant $Alap 'IT:(OI)(CI)F'
# Term: Termelés teljes, Foni teljes
icacls "$Munka\Term" /inheritance:r /grant $Alap 'Termelés:(OI)(CI)F' 'Foni:(OI)(CI)F'
# Hasznos: IT teljes, a többi csoport és Foni olvas
icacls "$Munka\Hasznos" /inheritance:r /grant $Alap 'IT:(OI)(CI)F' 'Gazdasági:(OI)(CI)RX' 'Termelés:(OI)(CI)RX' 'Foni:(OI)(CI)RX'
# Közös: IT és Foni teljes, a többi csoport olvas
icacls "$Munka\Közös" /inheritance:r /grant $Alap 'IT:(OI)(CI)F' 'Foni:(OI)(CI)F' 'Gazdasági:(OI)(CI)RX' 'Termelés:(OI)(CI)RX'
# Információk: IT és Foni teljes, mindenki más (Users) olvas
icacls "$Munka\Információk" /inheritance:r /grant $Alap 'IT:(OI)(CI)F' 'Foni:(OI)(CI)F' 'Users:(OI)(CI)RX'

# Ellenőrzés
foreach ($m in Get-ChildItem $Munka -Directory) {
    icacls $m.FullName
}
