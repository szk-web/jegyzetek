# 3_felhasznalok.ps1 - OU-k, csoportok, dolgozók, belépési idő, jelszóházirendek
# Ékezetek vannak benne: futtatás előtt BOM-os átmentés (Get-Content -Encoding UTF8 -Raw | Set-Content -Encoding UTF8)!

# ===== VÁLTOZÓK =====
$Domain    = 'VIZSGA.LOCAL'
$DN        = 'DC=VIZSGA,DC=LOCAL'
$FoOU      = 'Biztosító'
$Osztalyok = 'Sales', 'Marketing', 'HR'          # al-OU-k, a csoport neve: G_<osztály>
$Jelszo    = 'A123456a@'
$Dolgozok  = @(
    @{ Vezetek = 'Kiss';   Uto = 'Attila'; Login = 'kiss.attila'; Osztaly = 'Sales' }
    @{ Vezetek = 'Nagy';   Uto = 'Péter';  Login = 'nagy.peter';  Osztaly = 'Marketing' }
    @{ Vezetek = 'Kovács'; Uto = 'Éva';    Login = 'kovacs.eva';  Osztaly = 'HR' }
)
# Belépési idő: hétfő-péntek 8-22 óra (magyar téli idő, UTC+1 -> UTC 7-21). 21 bájt, vasárnaptól napi 3 bájt.
$Ora       = [byte[]](0,0,0, 128,255,31, 128,255,31, 128,255,31, 128,255,31, 128,255,31, 0,0,0)
$MinHossz  = 5                                   # tartományi jelszóhossz (csak számok is lehet)
$SalesPSO  = 'Sales_Jelszo'                      # finomhangolt jelszóházirend a Sales-nek
$SalesHossz= 8
# ====================

# Fő OU, benne az osztályok OU-ja és G_ csoportja
New-ADOrganizationalUnit -Name $FoOU -Path $DN
foreach ($o in $Osztalyok) {
    New-ADOrganizationalUnit -Name $o -Path "OU=$FoOU,$DN"
    New-ADGroup -Name "G_$o" -GroupScope Global -GroupCategory Security -Path "OU=$o,OU=$FoOU,$DN"
}

# Dolgozók a saját osztályuk OU-jában, csoporttagság, belépési idő
foreach ($d in $Dolgozok) {
    $Teljes = "$($d.Vezetek) $($d.Uto)"
    New-ADUser -Name $Teljes -DisplayName $Teljes -GivenName $d.Uto -Surname $d.Vezetek `
        -SamAccountName $d.Login -UserPrincipalName "$($d.Login)@$Domain" -Path "OU=$($d.Osztaly),OU=$FoOU,$DN" `
        -AccountPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force) `
        -CannotChangePassword $true -PasswordNeverExpires $true -Enabled $true
    Add-ADGroupMember -Identity "G_$($d.Osztaly)" -Members $d.Login
    Set-ADUser -Identity $d.Login -Replace @{ logonHours = $Ora }
}

# Tartományi jelszóházirend: 5 karakter, bonyolultság nélkül
Set-ADDefaultDomainPasswordPolicy -Identity $Domain -MinPasswordLength $MinHossz -ComplexityEnabled $false

# Sales: finomhangolt jelszóházirend (PSO) - min. 8 karakter, bonyolultság, zárolás 5 hiba után 30 percre
New-ADFineGrainedPasswordPolicy -Name $SalesPSO -Precedence 10 -MinPasswordLength $SalesHossz -ComplexityEnabled $true `
    -LockoutThreshold 5 -LockoutDuration '00:30:00' -LockoutObservationWindow '00:30:00'
Add-ADFineGrainedPasswordPolicySubject -Identity $SalesPSO -Subjects 'G_Sales'

# Ellenőrzés
Get-ADOrganizationalUnit -Filter * -SearchBase "OU=$FoOU,$DN" | Select-Object Name | Format-List
Get-ADUser -Filter * -SearchBase "OU=$FoOU,$DN" -Properties CannotChangePassword, PasswordNeverExpires, MemberOf |
    Select-Object Name, SamAccountName, CannotChangePassword, PasswordNeverExpires, MemberOf | Format-List
Get-ADDefaultDomainPasswordPolicy | Select-Object MinPasswordLength, ComplexityEnabled | Format-List
Get-ADUserResultantPasswordPolicy -Identity 'kiss.attila' | Select-Object Name, MinPasswordLength, ComplexityEnabled | Format-List
