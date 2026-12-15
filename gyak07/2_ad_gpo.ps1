# 2_ad_gpo.ps1 - AD DS, DNS, reverz zóna, OU, felhasználók, GPO
# Az 1. rész végén a szerver újraindul, a 2. részt utána futtasd (CEGEM\Administrator).

# ===== 1. rész: szerepkörök és új tartomány =====
$Domain  = 'cegem.local'
$NetBios = 'CEGEM'
$Jelszo  = 'P@ssw0rd123'

Install-WindowsFeature -Name AD-Domain-Services, DNS, GPMC -IncludeManagementTools
Install-ADDSForest -DomainName $Domain -DomainNetbiosName $NetBios -InstallDns -Force `
    -SafeModeAdministratorPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force)

# ===== 2. rész: újraindulás után =====
$Domain     = 'cegem.local'
$DN         = 'DC=cegem,DC=local'
$Halozat    = '192.168.50.0/24'
$RevZona    = '50.168.192.in-addr.arpa'         # a hálózat első 3 száma fordítva
$Szerver    = 'dc-ceg-01.cegem.local'
$OU         = 'Penzugy'
$Csoport    = 'G_Penzugy'
$Felhasznalok = 'kiss.anna', 'nagy.bela'
$UserJelszo = 'Ceg2026!'
$GPO        = 'Penzugy_Policy'

# Reverz zóna és PTR rekord (192.168.50.1 -> dc-ceg-01.cegem.local)
Add-DnsServerPrimaryZone -NetworkID $Halozat -ReplicationScope Domain
Add-DnsServerResourceRecordPtr -ZoneName $RevZona -Name '1' -PtrDomainName $Szerver

# OU, csoport, felhasználók
New-ADOrganizationalUnit -Name $OU -Path $DN
New-ADGroup -Name $Csoport -GroupScope Global -GroupCategory Security -Path "OU=$OU,$DN"
foreach ($u in $Felhasznalok) {
    New-ADUser -Name $u -SamAccountName $u -UserPrincipalName "$u@$Domain" -Path "OU=$OU,$DN" `
        -AccountPassword (ConvertTo-SecureString $UserJelszo -AsPlainText -Force) -Enabled $true
    Add-ADGroupMember -Identity $Csoport -Members $u
}

# GPO: létrehozás, kapcsolás az OU-hoz, Vezérlőpult tiltása
New-GPO -Name $GPO | New-GPLink -Target "OU=$OU,$DN"
Set-GPRegistryValue -Name $GPO -Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer' `
    -ValueName 'NoControlPanel' -Type DWord -Value 1
