# 3_felhasznalok.ps1 - Biztosító OU, Uzletkotok csoport, dolgozók, belépési idő, jelszóházirend
# Ékezetek vannak benne: futtatás előtt BOM-os átmentés (Get-Content -Encoding UTF8 -Raw | Set-Content -Encoding UTF8)!

# ===== VÁLTOZÓK =====
$Domain   = 'MODULZARO.LOCAL'
$DN       = 'DC=MODULZARO,DC=LOCAL'
$OU       = 'Biztosító'
$Csoport  = 'Uzletkotok'
$Jelszo   = 'Vizsga2019'
$Dolgozok = @(
    @{ Vezetek = 'Dolgos';  Uto = 'Márton';  Login = 'dolgos.marton' }
    @{ Vezetek = 'Szorgos'; Uto = 'Mariann'; Login = 'szorgos.mariann' }
)
# Belépési idő: hétfő-péntek 6-21 óra (magyar téli idő). 21 bájt: vasárnaptól napi 3 bájt, UTC szerint.
$Ora      = [byte[]](0,0,0, 224,255,15, 224,255,15, 224,255,15, 224,255,15, 224,255,15, 0,0,0)
$MinHossz = 4                      # jelszóhossz
$Komplex  = $false                 # csak számokból álló jelszó is lehet
# ====================

# OU + globális biztonsági csoport
New-ADOrganizationalUnit -Name $OU -Path $DN
New-ADGroup -Name $Csoport -GroupScope Global -GroupCategory Security -Path "OU=$OU,$DN"

# Dolgozók: teljes név, bejelentkezési név, jelszó nem módosítható, nem jár le, csoporttag, belépési idő
foreach ($d in $Dolgozok) {
    $Teljes = "$($d.Vezetek) $($d.Uto)"
    New-ADUser -Name $Teljes -DisplayName $Teljes -GivenName $d.Uto -Surname $d.Vezetek `
        -SamAccountName $d.Login -UserPrincipalName "$($d.Login)@$Domain" -Path "OU=$OU,$DN" `
        -AccountPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force) `
        -CannotChangePassword $true -PasswordNeverExpires $true -Enabled $true
    Add-ADGroupMember -Identity $Csoport -Members $d.Login
    Set-ADUser -Identity $d.Login -Replace @{ logonHours = $Ora }
}

# Jelszóházirend: 4 karakter, bonyolultság nélkül
Set-ADDefaultDomainPasswordPolicy -Identity $Domain -MinPasswordLength $MinHossz -ComplexityEnabled $Komplex

# Ellenőrzés
Get-ADUser -Filter * -SearchBase "OU=$OU,$DN" -Properties DisplayName, CannotChangePassword, PasswordNeverExpires |
    Select-Object Name, SamAccountName, CannotChangePassword, PasswordNeverExpires | Format-List
Get-ADGroupMember $Csoport | Select-Object Name | Format-List
Get-ADDefaultDomainPasswordPolicy | Select-Object MinPasswordLength, ComplexityEnabled | Format-List
