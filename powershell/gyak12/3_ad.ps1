# 3_ad.ps1 - CSV, OU-k, csoportok, felhasználók | tartományi házirend + PSO (6-9. pont)
# Ékezetes nevek vannak benne: fájlból futtatás előtt BOM-os átmentés!

# ===== VÁLTOZÓK =====
$Domain     = 'keknyil.local'                        # a tartomány neve
$DN         = 'DC=keknyil,DC=local'                  # ugyanaz DN-formában
$FoOU       = 'Keknyil'                              # a fő OU
$Jelszo     = 'Keknyil2026!'                         # a felhasználók jelszava
$CsvUt      = 'C:\dolgozok.csv'                      # a CSV helye
$MinHossz   = 8                                      # mindenkinek: legalább ennyi karakter
$Komplex    = $true                                  # bonyolult jelszó
$Kuszob     = 3                                      # ennyi rossz jelszó után zárol
$Zarolas    = '00:30:00'                             # ennyi időre (óó:pp:mm)
$PsoCsoport = 'G_Iroda'                              # kinek kell szigorúbb jelszóházirend
$PsoHossz   = 12                                     # nekik legalább ennyi karakter
# ====================

# 7) A CSV elkészítése (a záró "@ a sor LEGELEJÉN!)
@"
Vezeteknev,Keresztnev,Felhasznalonev,Osztaly
Varga,Zsófia,varga.zsofia,Iroda
Molnár,Péter,molnar.peter,Iroda
Balogh,Ádám,balogh.adam,Szallitas
Farkas,Nóra,farkas.nora,Szallitas
Lakatos,Dániel,lakatos.daniel,Szallitas
"@ | Out-File -FilePath $CsvUt -Encoding UTF8
$Dolgozok  = Import-Csv -Path $CsvUt -Encoding UTF8                                    # a lista a fájlból
$Osztalyok = $Dolgozok.Osztaly | Sort-Object -Unique                                    # minden osztály egyszer: Iroda, Szallitas

# 6) OU-k és csoportok - ELŐBB, a felhasználók előtt
New-ADOrganizationalUnit -Name $FoOU -Path $DN                                          # fő OU
foreach ($o in $Osztalyok) {                                                            # minden osztályra:
    New-ADOrganizationalUnit -Name $o -Path "OU=$FoOU,$DN"                              # al-OU
    New-ADGroup -Name "G_$o" -GroupScope Global -GroupCategory Security -Path "OU=$o,OU=$FoOU,$DN"   # globális biztonsági csoport
}

# 7) Felhasználók a CSV-ből: saját OU, saját csoport
foreach ($d in $Dolgozok) {                                                             # minden sorra:
    $Teljes = "$($d.Vezeteknev) $($d.Keresztnev)"                                       # teljes név = megjelenített név
    New-ADUser -Name $Teljes -DisplayName $Teljes -GivenName $d.Keresztnev -Surname $d.Vezeteknev `
        -SamAccountName $d.Felhasznalonev -UserPrincipalName "$($d.Felhasznalonev)@$Domain" `
        -Path "OU=$($d.Osztaly),OU=$FoOU,$DN" `
        -AccountPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force) -Enabled $true   # fiók létrehozása
    Add-ADGroupMember -Identity "G_$($d.Osztaly)" -Members $d.Felhasznalonev            # a csoportjába
}

# 8) Tartományi jelszó- és zárolási házirend - mindenkire
Set-ADDefaultDomainPasswordPolicy -Identity $Domain -MinPasswordLength $MinHossz -ComplexityEnabled $Komplex                      # hossz + bonyolultság
Set-ADDefaultDomainPasswordPolicy -Identity $Domain -LockoutThreshold $Kuszob -LockoutDuration $Zarolas -LockoutObservationWindow $Zarolas   # zárolás

# 9) Külön jelszóházirend (PSO) a G_Iroda-nak - felülírja a tartományit
New-ADFineGrainedPasswordPolicy -Name "PSO_$PsoCsoport" -Precedence 10 -MinPasswordLength $PsoHossz -ComplexityEnabled $true   # PSO létrehozása
Add-ADFineGrainedPasswordPolicySubject -Identity "PSO_$PsoCsoport" -Subjects $PsoCsoport                                     # a csoportra kötjük

# Ellenőrzés
Get-ADUser -Filter * -SearchBase "OU=$FoOU,$DN" | Select-Object Name, DistinguishedName                      # ki melyik OU-ban
foreach ($o in $Osztalyok) { Get-ADGroupMember -Identity "G_$o" | Select-Object @{n='Csoport'; e={"G_$o"}}, Name }   # csoporttagok
Get-ADDefaultDomainPasswordPolicy | Select-Object MinPasswordLength, ComplexityEnabled, LockoutThreshold, LockoutDuration   # 8, True, 3, 00:30:00
Get-ADUserResultantPasswordPolicy -Identity 'varga.zsofia' | Select-Object Name, MinPasswordLength            # PSO_G_Iroda, 12
