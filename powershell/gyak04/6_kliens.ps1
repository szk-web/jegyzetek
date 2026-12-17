# 6_kliens.ps1 - kliens: DHCP, tartomány, ellenőrzés (H:, K:, internet)
# Három rész: a 2. rész végén a kliens újraindul.

# ===== 1. rész: dinamikus IP (DHCP) =====
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
Set-NetIPInterface -InterfaceAlias $Adapter -Dhcp Enabled
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ResetServerAddresses
Set-TimeZone -Id 'Central Europe Standard Time'
ipconfig /renew
Get-NetIPConfiguration                     # 172.16.10.20-50 (nem .44), átjáró és DNS 172.16.10.1
# Ha nem kap címet: statikus, a DHCP-tartományon kívül:
# New-NetIPAddress -InterfaceAlias $Adapter -IPAddress 172.16.10.100 -PrefixLength 24 -DefaultGateway 172.16.10.1
# Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses 172.16.10.1

# ===== 2. rész: belépés a tartományba (kérdezés nélkül) =====
$Domain      = 'MODULZARO.LOCAL'
$Admin       = 'MODULZARO\Administrator'
$AdminJelszo = '123456aA'                  # a szerver rendszergazda-jelszava
$cred = New-Object System.Management.Automation.PSCredential($Admin, (ConvertTo-SecureString $AdminJelszo -AsPlainText -Force))
Add-Computer -DomainName $Domain -Credential $cred -Force -Restart

# ===== 3. rész: ellenőrzés dolgozóként (MODULZARO\dolgos.marton, sima PowerShell) =====
whoami
Get-PSDrive -Name H, K
Test-NetConnection -ComputerName 8.8.8.8 | Select-Object ComputerName, PingSucceeded | Format-List
Resolve-DnsName bme.hu
