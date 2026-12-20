# 4_mappak.ps1 - mappák jogokkal, megosztás | puha kvóta, fájlszűrés | K: bejelentkezési szkripttel (10-13. pont)

# ===== VÁLTOZÓK =====
$Gyoker     = 'C:\Aranykalasz'                       # ebben jönnek létre a mappák
$Alap       = 'Administrators:(OI)(CI)F', 'SYSTEM:(OI)(CI)F'   # mindig kell: rendszergazdák + SYSTEM teljes
$Mappak = @(                                         # mappa neve + jogai
    @{ Nev = 'Pekseg'; Jogok = 'G_Pekseg:(OI)(CI)M' }
    @{ Nev = 'Bolt';   Jogok = 'G_Bolt:(OI)(CI)M', 'G_Pekseg:(OI)(CI)RX' }
    @{ Nev = 'Kozos';  Jogok = 'Domain Users:(OI)(CI)M' }
)
$MegosztJog = 'Everyone'                             # megosztási jog (a tényleges jogot az NTFS adja)
$Mappa      = 'C:\Aranykalasz\Bolt'                  # puha kvóta erre a mappára
$Kvota      = 300MB                                  # 300 MB
$SzuroMappa = 'C:\Aranykalasz\Kozos'                 # ide ne lehessen menteni...
$Tiltott    = '*.exe', '*.mp4'                       # ...ilyen fájlokat
$DN         = 'DC=aranykalasz,DC=local'              # tartomány DN-formában
$FoOU       = 'Aranykalasz'                          # ennek az OU-nak minden felhasználója kapja a K:-t
$Szerver    = 'AK-DC01'                              # a szerver neve
$Megosztas  = 'Kozos'                                # a megosztás NEVE
$Betu       = 'K:'                                   # meghajtóbetű
$Szkript    = 'kozos.cmd'                            # a bejelentkezési szkript neve
# ====================

# 10) Mappák, jogok, megosztás
foreach ($m in $Mappak) {                                             # a { } közti 4 sor minden mappára lefut
    $Ut = "$Gyoker\$($m.Nev)"                                         # C:\Aranykalasz\Pekseg ...
    New-Item -ItemType Directory -Path $Ut -Force                     # mappa
    icacls $Ut /inheritance:r /grant $Alap $m.Jogok                   # öröklés ki + alap + a mappa jogai
    New-SmbShare -Name $m.Nev -Path $Ut -FullAccess $MegosztJog       # megosztás a mappa nevével
}

# 11-12) Puha kvóta és fájlszűrés - a mappák UTÁN
New-FsrmQuota -Path $Mappa -Size $Kvota -SoftLimit                                    # puha kvóta: csak figyelmeztet
New-FsrmFileGroup -Name 'Tiltott fajlok' -IncludePattern $Tiltott                     # fájlcsoport
New-FsrmFileScreen -Path $SzuroMappa -IncludeGroup 'Tiltott fajlok' -Active           # -Active = tényleg tilt

# 13) K: meghajtó minden dolgozónak - bejelentkezési szkript a NETLOGON-ban
$Netlogon = (Get-SmbShare -Name NETLOGON).Path                                        # a NETLOGON mappa helye
$Sorok = @(                                                                           # a szkript sorai
    "net use $Betu \\$Szerver\$Megosztas /persistent:no"                              # net use K: \\AK-DC01\Kozos
)
Set-Content -Path "$Netlogon\$Szkript" -Value $Sorok -Encoding Oem                    # kozos.cmd
foreach ($u in Get-ADUser -Filter * -SearchBase "OU=$FoOU,$DN") {                     # minden dolgozóra:
    Set-ADUser -Identity $u -ScriptPath $Szkript                                      # bejelentkezési szkript a fiókban
}

# Ellenőrzés
foreach ($m in $Mappak) { icacls "$Gyoker\$($m.Nev)" }                                # jogok, örökölt (I) nincs
Get-SmbShare | Where-Object Path -like "$Gyoker*" | Select-Object Name, Path          # 3 megosztás
Get-FsrmQuota | Select-Object Path, Size, SoftLimit                                   # 314572800 = 300 MB, SoftLimit True
Get-FsrmFileScreen | Select-Object Path, IncludeGroup, Active                         # Kozos, Active True
Get-Content "$Netlogon\$Szkript"                                                      # net use K: \\AK-DC01\Kozos ...
Get-ADUser -Filter * -SearchBase "OU=$FoOU,$DN" -Properties ScriptPath | Select-Object SamAccountName, ScriptPath   # mindenkinél kozos.cmd
