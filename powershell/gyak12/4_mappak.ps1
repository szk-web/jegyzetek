# 4_mappak.ps1 - home mappák H:-ként | automatikus kvóta sablonnal | közös mappa (10-12. pont)

# ===== VÁLTOZÓK =====
$Alap          = 'Administrators:(OI)(CI)F', 'SYSTEM:(OI)(CI)F'   # minden mappán: rendszergazdák és SYSTEM teljes
$NetBios       = 'KEKNYIL'                           # rövid tartománynév
$DN            = 'DC=keknyil,DC=local'               # tartomány DN-formában
$FoOU          = 'Keknyil'                           # ennek az OU-nak (és al-OU-inak) minden felhasználója
$Szerver       = 'KN-DC01'                           # a szerver neve
$HomeGyoker    = 'E:\Homes'                          # a home mappák helye
$HomeMegosztas = 'Homes'                             # a megosztás neve
$Betu          = 'H:'                                # a meghajtó betűje
$Sablon        = 'Home100'                           # kvótasablon neve
$SablonMeret   = 100MB                               # home mappánként legfeljebb ennyi
$Gyoker        = 'C:\Keknyil'                        # a közös mappa szülője
$Mappak = @(                                         # mappa neve + jogai
    @{ Nev = 'Kozos'; Jogok = 'Domain Users:(OI)(CI)M' }   # tartomány minden felhasználója módosíthat
)
$MegosztJog    = 'Everyone'                          # megosztási jog (a tényleges jogot az NTFS adja)
# ====================

# 10) Home mappák: saját mappa, teljes jog, H: a fiókban
New-Item -ItemType Directory -Path $HomeGyoker -Force                                 # gyökér
icacls $HomeGyoker /inheritance:r /grant $Alap                                        # gyökérre csak rendszergazdák -> másét nem látja
New-SmbShare -Name $HomeMegosztas -Path $HomeGyoker -FullAccess $MegosztJog           # megosztás
foreach ($u in Get-ADUser -Filter * -SearchBase "OU=$FoOU,$DN") {                     # minden felhasználóra (al-OU-k is):
    $Login = $u.SamAccountName                                                        # bejelentkezési név
    New-Item -ItemType Directory -Path "$HomeGyoker\$Login" -Force                    # saját mappa
    icacls "$HomeGyoker\$Login" /grant "$NetBios\${Login}:(OI)(CI)F"                  # saját mappáján teljes jog
    Set-ADUser -Identity $Login -HomeDirectory "\\$Szerver\$HomeMegosztas\$Login" -HomeDrive $Betu   # H: belépéskor
}

# 11) Automatikus kvóta: minden home mappa (a későbbiek is) legfeljebb 100 MB
New-FsrmQuotaTemplate -Name $Sablon -Size $SablonMeret                                # sablon (alapból kemény)
New-FsrmAutoQuota -Path $HomeGyoker -Template $Sablon                                 # minden almappára automatikusan

# 12) Közös mappa
foreach ($m in $Mappak) {                                                             # minden közös mappára:
    $Ut = "$Gyoker\$($m.Nev)"                                                         # a mappa útja
    New-Item -ItemType Directory -Path $Ut -Force                                     # létrehozás (a szülővel együtt)
    icacls $Ut /inheritance:r /grant $Alap $m.Jogok                                   # öröklés ki, alapjogok + saját jog
    New-SmbShare -Name $m.Nev -Path $Ut -FullAccess $MegosztJog                       # megosztás
}

# Ellenőrzés
Get-ADUser -Filter * -SearchBase "OU=$FoOU,$DN" -Properties HomeDirectory, HomeDrive | Select-Object SamAccountName, HomeDirectory, HomeDrive   # H: mindenkinél
icacls "$HomeGyoker\balogh.adam"                                                      # KEKNYIL\balogh.adam:(OI)(CI)(F)
Get-FsrmAutoQuota | Select-Object Path, Template                                      # E:\Homes, Home100
Get-FsrmQuota | Select-Object Path, Size                                              # minden home mappa: 104857600 = 100 MB
icacls "$Gyoker\Kozos"                                                                # Domain Users:(OI)(CI)(M), örökölt (I) nincs
Get-SmbShare | Where-Object Name -in 'Homes', 'Kozos'                                 # két megosztás
