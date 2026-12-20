# 3_ad.ps1 - OU-k, csoportok, felhasználók, számozott eladók | belépési idő | jelszóházirend (6-9. pont)
# Ékezetes nevek vannak benne: fájlból futtatás előtt BOM-os átmentés!

# ===== VÁLTOZÓK =====
$Domain     = 'aranykalasz.local'                    # a tartomány neve
$DN         = 'DC=aranykalasz,DC=local'              # ugyanaz DN-formában
$FoOU       = 'Aranykalasz'                          # a fő OU
$Osztalyok  = 'Pekseg', 'Bolt'                       # az alatta lévő OU-k; csoportjuk: G_Pekseg, G_Bolt
$Jelszo     = 'Aranykalasz1!'                        # a felhasználók jelszava
$Dolgozok   = @(                                     # név + OU
    @{ Vezetek = 'Kovács'; Uto = 'Gábor'; Login = 'kovacs.gabor'; OU = 'Pekseg' }
    @{ Vezetek = 'Szűcs';  Uto = 'Hanna'; Login = 'szucs.hanna';  OU = 'Pekseg' }
)
$SzamOU     = 'Bolt'                                 # a számozott felhasználók OU-ja (és G_ csoportja)
$Elotag     = 'elado'                                # elado01, elado02, ...
$Darab      = 3                                      # hány darab
$IdoCsoport = 'G_Bolt'                               # kinek korlátozzuk a belépési időt
$Ora = [byte[]](0,0,0, 128,127,0, 128,127,0, 128,127,0, 128,127,0, 128,127,0, 0,0,0)   # H-P 8-16 helyi
$MinHossz   = 10                                     # jelszó legalább ennyi karakter
$MaxKor     = '90.00:00:00'                          # legfeljebb 90 napig érvényes
# ====================

# 6) OU-k és csoportok - ELŐBB, a felhasználók előtt
New-ADOrganizationalUnit -Name $FoOU -Path $DN                                          # fő OU
foreach ($o in $Osztalyok) {                                                            # minden osztályra:
    New-ADOrganizationalUnit -Name $o -Path "OU=$FoOU,$DN"                              # al-OU
    New-ADGroup -Name "G_$o" -GroupScope Global -GroupCategory Security -Path "OU=$o,OU=$FoOU,$DN"   # globális biztonsági csoport
}

# 7) Felhasználók a listából + számozott eladók
foreach ($d in $Dolgozok) {                                                             # minden dolgozóra:
    $Teljes = "$($d.Vezetek) $($d.Uto)"                                                 # teljes név
    New-ADUser -Name $Teljes -DisplayName $Teljes -GivenName $d.Uto -Surname $d.Vezetek `
        -SamAccountName $d.Login -UserPrincipalName "$($d.Login)@$Domain" `
        -Path "OU=$($d.OU),OU=$FoOU,$DN" `
        -AccountPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force) -Enabled $true   # fiók
    Add-ADGroupMember -Identity "G_$($d.OU)" -Members $d.Login                          # a saját csoportjába
}
foreach ($i in 1..$Darab) {                                                             # 1, 2, 3
    $u = "$Elotag{0:D2}" -f $i                                                          # 1 -> elado01
    New-ADUser -Name $u -SamAccountName $u -UserPrincipalName "$u@$Domain" -Path "OU=$SzamOU,OU=$FoOU,$DN" `
        -AccountPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force) -Enabled $true   # fiók
    Add-ADGroupMember -Identity "G_$SzamOU" -Members $u                                 # G_Bolt-ba
}

# 8) Belépési idő a G_Bolt minden tagjának
foreach ($t in Get-ADGroupMember -Identity $IdoCsoport) {                               # a csoport tagjaira:
    Set-ADUser -Identity $t -Replace @{ logonHours = $Ora }                             # H-P 8-16
}

# 9) Tartományi jelszóházirend - beállításonként külön sor
Set-ADDefaultDomainPasswordPolicy -Identity $Domain -MinPasswordLength $MinHossz       # legalább 10 karakter
Set-ADDefaultDomainPasswordPolicy -Identity $Domain -MaxPasswordAge $MaxKor            # legfeljebb 90 nap

# Ellenőrzés
Get-ADUser -Filter * -SearchBase "OU=$FoOU,$DN" | Select-Object Name, DistinguishedName      # ki melyik OU-ban
foreach ($o in $Osztalyok) { Get-ADGroupMember -Identity "G_$o" | Select-Object @{n='Csoport'; e={"G_$o"}}, Name }   # csoporttagok
net user elado01 /domain | Select-String 'Logon hours' -Context 0,6                     # Monday-Friday 8:00 AM - 4:00 PM
Get-ADDefaultDomainPasswordPolicy | Select-Object MinPasswordLength, MaxPasswordAge      # 10, 90.00:00:00
