# 4_kliens_teszt.ps1 - KLIENS-SEC: dinamikus IP, név, tartomány, diagnosztika
# Három rész: az 1. és a 2. rész végén a kliens újraindul.

# ===== 1. rész: dinamikus IP (DHCP), név =====
$Nev = 'KLIENS-SEC'

$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
Set-NetIPInterface -InterfaceAlias $Adapter -Dhcp Enabled
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ResetServerAddresses
Set-TimeZone -Id 'Central Europe Standard Time'
Rename-Computer -NewName $Nev -Force -Restart

# ===== 2. rész: belépés a tartományba (kérdezés nélkül) =====
$Domain      = 'biztonsag.local'
$Admin       = 'BIZTONSAG\Administrator'
$AdminJelszo = 'Password123'
$cred = New-Object System.Management.Automation.PSCredential($Admin, (ConvertTo-SecureString $AdminJelszo -AsPlainText -Force))
Add-Computer -DomainName $Domain -Credential $cred -Force -Restart

# ===== 3. rész: diagnosztika (újraindulás után) =====
$Szerver = 'GW-DC-01'
$Kulso   = '8.8.8.8'

foreach ($Port in 53, 88, 389) {                 # DNS, Kerberos, LDAP
    Test-NetConnection -ComputerName $Szerver -Port $Port | Select-Object ComputerName, RemotePort, TcpTestSucceeded
}
Test-NetConnection -ComputerName $Kulso | Select-Object ComputerName, PingSucceeded | Format-List   # internet a NAT-on át
