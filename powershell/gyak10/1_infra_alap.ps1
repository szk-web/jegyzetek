# 1_infra_alap.ps1 - DC-PROD-01: IP, név, AD DS + DNS, OU, csoport, felhasználók
# Három rész: az 1. és a 2. rész végén a szerver újraindul.

# ===== 1. rész: IP, DNS, időzóna, név =====
$Nev    = 'DC-PROD-01'
$IP     = '192.168.100.1'
$Prefix = 24
$Atjaro = '192.168.100.254'
$DNS    = '127.0.0.1'

$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix -DefaultGateway $Atjaro
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses $DNS
Set-TimeZone -Id 'Central Europe Standard Time'
Rename-Computer -NewName $Nev -Force -Restart

# ===== 2. rész: AD DS + DNS, új tartomány (újraindulás után, Administrator) =====
$Domain  = 'prod.local'
$NetBios = 'PROD'
$Jelszo  = 'P@ssw0rd123'

Install-WindowsFeature -Name AD-Domain-Services, DNS -IncludeManagementTools
Install-ADDSForest -DomainName $Domain -DomainNetbiosName $NetBios -InstallDns -Force `
    -SafeModeAdministratorPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force)

# ===== 3. rész: OU, csoport, felhasználók (újraindulás után, PROD\Administrator) =====
$Domain       = 'prod.local'
$DN           = 'DC=prod,DC=local'
$OU           = 'Projektek'
$Csoport      = 'G_ProjektTagok'
$Felhasznalok = 'vezeto1', 'fejleszto1', 'tesztelo1'
$UserJelszo   = 'Prod2026!'

New-ADOrganizationalUnit -Name $OU -Path $DN
New-ADGroup -Name $Csoport -GroupScope Global -GroupCategory Security -Path "OU=$OU,$DN"
foreach ($u in $Felhasznalok) {
    New-ADUser -Name $u -SamAccountName $u -UserPrincipalName "$u@$Domain" -Path "OU=$OU,$DN" `
        -AccountPassword (ConvertTo-SecureString $UserJelszo -AsPlainText -Force) -Enabled $true
    Add-ADGroupMember -Identity $Csoport -Members $u
}

# Ellenőrzés
Get-ADUser -Filter * -SearchBase "OU=$OU,$DN" | Select-Object Name, Enabled
Get-ADGroupMember $Csoport | Select-Object Name
