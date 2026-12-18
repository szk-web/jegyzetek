# 2_felhasznalok.ps1 - helyi csoportok, felhasználók, csoporttagság
# Ékezetek vannak benne: futtatás előtt BOM-os átmentés (Get-Content -Encoding UTF8 -Raw | Set-Content -Encoding UTF8)!

# ===== VÁLTOZÓK =====
$Csoportok    = 'Gazdasági', 'IT', 'Termelés'
$Felhasznalok = 'Gazd1', 'Gazd2', 'IT1', 'Term1', 'Term2', 'Term3', 'Foni', 'Admin', 'Teszt'
$Jelszo       = 'Password123'          # a feladat nem ad meg jelszót
# ====================

# 1) Csoportok
foreach ($cs in $Csoportok) {
    New-LocalGroup -Name $cs
}

# 2) Felhasználók - mindenki "sima felhasználó": a Users csoport tagja
foreach ($f in $Felhasznalok) {
    New-LocalUser -Name $f -Password (ConvertTo-SecureString $Jelszo -AsPlainText -Force) -PasswordNeverExpires -AccountNeverExpires
    Add-LocalGroupMember -Group 'Users' -Member $f
}

# 3) Mindenki a saját csoportjába
Add-LocalGroupMember -Group 'Gazdasági' -Member 'Gazd1', 'Gazd2'
Add-LocalGroupMember -Group 'IT'        -Member 'IT1'
Add-LocalGroupMember -Group 'Termelés'  -Member 'Term1', 'Term2', 'Term3'

# Ellenőrzés
Get-LocalUser -Name $Felhasznalok | Select-Object Name, Enabled | Format-List
foreach ($cs in $Csoportok) {
    "$cs : " + ((Get-LocalGroupMember -Group $cs).Name -join ', ')
}
