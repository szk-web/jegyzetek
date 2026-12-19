# 3_ad.ps1 - OU-k, csoportok, felhasználók, belépési idő (7-9. pont)
# Ékezetes nevek vannak benne: fájlból futtatás előtt BOM-os átmentés!

# ===== VÁLTOZÓK =====
$Domain    = 'zoldkert.local'
$DN        = 'DC=zoldkert,DC=local'
$FoOU      = 'Zoldkert'                         # a fő OU
$Osztalyok = 'Iroda', 'Raktar'                  # az alatta lévő OU-k (csoport: G_Iroda, G_Raktar)
$Jelszo    = 'Zoldkert123!'
$Dolgozok  = @(
    @{ Vezetek = 'Fehér'; Uto = 'Lilla'; Login = 'feher.lilla'; OU = 'Iroda' }
    @{ Vezetek = 'Nagy';  Uto = 'Bence'; Login = 'nagy.bence';  OU = 'Iroda' }
    @{ Vezetek = 'Tóth';  Uto = 'Gergő'; Login = 'toth.gergo';  OU = 'Raktar' }
    @{ Vezetek = 'Kiss';  Uto = 'Réka';  Login = 'kiss.reka';   OU = 'Raktar' }
)
$IdoCsoport = 'G_Raktar'                        # kinek korlátozzuk a belépési időt
$Ora = [byte[]](0,0,0, 128,255,31, 128,255,31, 128,255,31, 128,255,31, 128,255,31, 0,0,0)   # H-P 8-22 (helyi)
# ====================

# 7) OU-k és csoportok
New-ADOrganizationalUnit -Name $FoOU -Path $DN
foreach ($o in $Osztalyok) {
    New-ADOrganizationalUnit -Name $o -Path "OU=$FoOU,$DN"
    New-ADGroup -Name "G_$o" -GroupScope Global -GroupCategory Security -Path "OU=$o,OU=$FoOU,$DN"
}

# 8) Felhasználók: a saját OU-jukba és csoportjukba, a jelszó soha nem jár le
foreach ($d in $Dolgozok) {
    $Teljes = "$($d.Vezetek) $($d.Uto)"
    New-ADUser -Name $Teljes -DisplayName $Teljes -GivenName $d.Uto -Surname $d.Vezetek `
        -SamAccountName $d.Login -UserPrincipalName "$($d.Login)@$Domain" `
        -Path "OU=$($d.OU),OU=$FoOU,$DN" `
        -AccountPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force) -PasswordNeverExpires $true -Enabled $true
    Add-ADGroupMember -Identity "G_$($d.OU)" -Members $d.Login
}

# 9) Belépési idő a G_Raktar tagjainak: hétköznap 8-22
foreach ($t in Get-ADGroupMember -Identity $IdoCsoport) {
    Set-ADUser -Identity $t -Replace @{ logonHours = $Ora }
}

# Ellenőrzés
Get-ADUser -Filter * -SearchBase "OU=$FoOU,$DN" | Select-Object Name, DistinguishedName
foreach ($o in $Osztalyok) { Get-ADGroupMember -Identity "G_$o" | Select-Object @{n='Csoport'; e={"G_$o"}}, Name }
net user toth.gergo /domain | Select-String 'Logon hours' -Context 0,6
