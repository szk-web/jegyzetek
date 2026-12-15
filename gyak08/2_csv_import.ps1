# 2_csv_import.ps1 - dolgozók felvétele CSV-ből

# ===== VÁLTOZÓK =====
$CsvUt      = 'C:\dolgozok.csv'
$Domain     = 'iroda.local'
$DN         = 'DC=iroda,DC=local'
$AlapJelszo = 'Iroda2026!'
# ====================

# 1) A CSV elkészítése (a záró "@ a sor legelején legyen!)
@"
Vezeteknev,Keresztnev,Reszleg,Felhasznalonev
Kovacs,Janos,HR,kovacs.janos
Szabo,Eszter,IT,szabo.eszter
Toth,Gabor,Sales,toth.gabor
Horvath,Zsofia,IT,horvath.zsofia
"@ | Out-File -FilePath $CsvUt -Encoding UTF8

# 2) Beolvasás
$Dolgozok  = Import-Csv -Path $CsvUt
$Reszlegek = $Dolgozok.Reszleg | Sort-Object -Unique        # HR, IT, Sales (mindegyik egyszer)

# 3) Részlegenként egy OU a tartomány gyökerében + egy globális biztonsági csoport (G_részleg) benne
foreach ($r in $Reszlegek) {
    New-ADOrganizationalUnit -Name $r -Path $DN
    New-ADGroup -Name "G_$r" -GroupScope Global -GroupCategory Security -Path "OU=$r,$DN"
}

# 4) Felhasználók a részlegük OU-jában, megjelenítendő név, UPN, jelszó, csoporttagság
foreach ($d in $Dolgozok) {
    $Teljes = "$($d.Vezeteknev) $($d.Keresztnev)"
    New-ADUser -Name $Teljes -DisplayName $Teljes -GivenName $d.Keresztnev -Surname $d.Vezeteknev `
        -SamAccountName $d.Felhasznalonev -UserPrincipalName "$($d.Felhasznalonev)@$Domain" `
        -Path "OU=$($d.Reszleg),$DN" -Enabled $true `
        -AccountPassword (ConvertTo-SecureString $AlapJelszo -AsPlainText -Force)
    Add-ADGroupMember -Identity "G_$($d.Reszleg)" -Members $d.Felhasznalonev
}

# 5) Ellenőrzés: az új felhasználók és csoporttagságaik
Get-ADUser -Filter "UserPrincipalName -like '*@$Domain'" -Properties DisplayName, MemberOf |
    Select-Object SamAccountName, DisplayName, UserPrincipalName, MemberOf
