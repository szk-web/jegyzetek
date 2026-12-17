# 8_kliens.ps1 - kliens: DHCP, tartomány, ellenőrzés
# Három rész: a 2. rész végén a kliens újraindul.

# ===== 1. rész: dinamikus IP (DHCP) =====
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
Set-NetIPInterface -InterfaceAlias $Adapter -Dhcp Enabled
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ResetServerAddresses
Set-TimeZone -Id 'Central Europe Standard Time'
ipconfig /renew
Get-NetIPConfiguration                     # 10.200.20.100-150 (nem .120-.130), átjáró és DNS 10.200.20.1
# Ha nem kap címet: statikus, a DHCP-tartományon kívül:
# New-NetIPAddress -InterfaceAlias $Adapter -IPAddress 10.200.20.200 -PrefixLength 24 -DefaultGateway 10.200.20.1
# Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses 10.200.20.1

# ===== 2. rész: belépés a tartományba (kérdezés nélkül) =====
$Domain      = 'VIZSGA.LOCAL'
$Admin       = 'VIZSGA\Administrator'
$AdminJelszo = 'A123456a@'                 # a szerver rendszergazda-jelszava
$cred = New-Object System.Management.Automation.PSCredential($Admin, (ConvertTo-SecureString $AdminJelszo -AsPlainText -Force))
Add-Computer -DomainName $Domain -Credential $cred -Force -Restart

# ===== 3. rész: ellenőrzés dolgozóként (pl. VIZSGA\kiss.attila, sima PowerShell) =====
whoami
Get-PSDrive -Name H, K
gpresult /r /scope user | Select-String 'Applied Group Policy' -Context 0,4
Invoke-WebRequest -Uri 'http://marketing.vizsga.local' -UseBasicParsing | Select-Object Content | Format-List
Test-NetConnection -ComputerName 8.8.8.8 | Select-Object ComputerName, PingSucceeded | Format-List
