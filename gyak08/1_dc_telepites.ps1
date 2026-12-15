# 1_dc_telepites.ps1 - DC-CORE-01: IP, név, AD DS + DNS, WinRM
# Három rész: az 1. és a 2. rész végén a szerver újraindul.

# ===== 1. rész: IP, DNS, időzóna, név =====
$Nev    = 'DC-CORE-01'
$IP     = '10.10.10.1'
$Prefix = 24
$Atjaro = '10.10.10.254'
$DNS    = '127.0.0.1'

$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix -DefaultGateway $Atjaro
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses $DNS
Set-TimeZone -Id 'Central Europe Standard Time'
Rename-Computer -NewName $Nev -Force -Restart

# ===== 2. rész: AD DS + DNS, új tartomány (újraindulás után, Administrator) =====
$Domain  = 'iroda.local'
$NetBios = 'IRODA'
$Jelszo  = 'P@ssw0rd123'

Install-WindowsFeature -Name AD-Domain-Services, DNS -IncludeManagementTools
Install-ADDSForest -DomainName $Domain -DomainNetbiosName $NetBios -InstallDns -Force `
    -SafeModeAdministratorPassword (ConvertTo-SecureString $Jelszo -AsPlainText -Force)

# ===== 3. rész: PowerShell Remoting (WinRM) + tűzfal (újraindulás után, IRODA\Administrator) =====
Enable-PSRemoting -Force
Enable-NetFirewallRule -DisplayGroup 'Windows Remote Management'
Get-Service WinRM | Select-Object Name, Status, StartType
Get-NetFirewallRule -DisplayGroup 'Windows Remote Management' | Select-Object DisplayName, Enabled, Profile
