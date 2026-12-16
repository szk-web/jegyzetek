# 2_ad_biztonsag.ps1 - biztonsag.local, jelszó- és zárolási házirend, OU, sec_admin
# Két rész: az 1. rész végén a szerver újraindul.

# ===== 1. rész: AD DS + DNS, új tartomány =====
$Domain  = 'biztonsag.local'
$NetBios = 'BIZTONSAG'
$Jelszo  = 'P@ssw0rd123'

Install-WindowsFeature -Name AD-Domain-Services, DNS -IncludeManagementTools
Install-ADDSForest -DomainName $Domain -DomainNetbiosName $NetBios -InstallDns -Force `
    -SafeModeAdministratorPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force)

# ===== 2. rész: házirend, OU, felhasználó (újraindulás után, BIZTONSAG\Administrator) =====
$Domain     = 'biztonsag.local'
$DN         = 'DC=biztonsag,DC=local'
$MinHossz   = 10
$Elozmeny   = 5
$Kuszob     = 3
$Zarolas    = '00:15:00'
$OU         = 'Rendszergazdak'
$Felh       = 'sec_admin'
$FelhJelszo = 'SecAdmin2026!@'
$Gep        = 'KLIENS-SEC'          # belépési próbához: 'KLIENS-SEC,GW-DC-01' (a DC is kell a listába)

# Jelszó- és fiókzárolási házirend egy parancsban
Set-ADDefaultDomainPasswordPolicy -Identity $Domain -MinPasswordLength $MinHossz -PasswordHistoryCount $Elozmeny `
    -ComplexityEnabled $true -LockoutThreshold $Kuszob -LockoutDuration $Zarolas -LockoutObservationWindow $Zarolas

# OU + felhasználó, aki csak a KLIENS-SEC gépre léphet be
New-ADOrganizationalUnit -Name $OU -Path $DN
New-ADUser -Name $Felh -SamAccountName $Felh -UserPrincipalName "$Felh@$Domain" -Path "OU=$OU,$DN" `
    -AccountPassword (ConvertTo-SecureString $FelhJelszo -AsPlainText -Force) -LogonWorkstations $Gep -Enabled $true

# Ellenőrzés
Get-ADDefaultDomainPasswordPolicy
Get-ADUser $Felh -Properties LogonWorkstations | Select-Object Name, DistinguishedName, LogonWorkstations, Enabled
