# 4_kliens_konfig.ps1 - KLIENS-DEV-01: IP, név, tartomány, végrehajtási házirend, proxy, tűzfal, folyamatlista
# Három rész: az 1. és a 2. rész végén a kliens újraindul.

# ===== 1. rész: IP, DNS, név =====
$IP     = '192.168.100.20'
$Prefix = 24
$Atjaro = '192.168.100.254'
$DNS    = '192.168.100.1'
$Nev    = 'KLIENS-DEV-01'

$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix -DefaultGateway $Atjaro
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses $DNS
Set-TimeZone -Id 'Central Europe Standard Time'
Rename-Computer -NewName $Nev -Force -Restart

# ===== 2. rész: belépés a tartományba (kérdezés nélkül) =====
$Domain      = 'prod.local'
$Admin       = 'PROD\Administrator'
$AdminJelszo = 'Password123'
$cred = New-Object System.Management.Automation.PSCredential($Admin, (ConvertTo-SecureString $AdminJelszo -AsPlainText -Force))
Add-Computer -DomainName $Domain -Credential $cred -Force -Restart

# ===== 3. rész: házirend, proxy, tűzfal, folyamatlista (újraindulás után, PROD\Administrator) =====
$Proxy    = '192.168.100.250:8080'
$Kivetel  = '*.prod.local'
$Kimenet  = '\\dc-prod-01\Projektek\kliens_folyamatok.txt'

# Szkriptfuttatási házirend
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine -Force

# Proxy a bejelentkezett felhasználónak (registry) + a rendszernek (WinHTTP)
$RegUt = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
Set-ItemProperty -Path $RegUt -Name ProxyEnable -Value 1
Set-ItemProperty -Path $RegUt -Name ProxyServer -Value $Proxy
Set-ItemProperty -Path $RegUt -Name ProxyOverride -Value "$Kivetel;<local>"
netsh winhttp set proxy proxy-server="$Proxy" bypass-list="$Kivetel"

# Nyilvános profil: bejövő kapcsolatok tiltása
Set-NetFirewallProfile -Profile Public -DefaultInboundAction Block

# Futó folyamatok listája a szerver megosztására
Get-Process | Out-File -FilePath $Kimenet

# Ellenőrzés
Get-ExecutionPolicy -List | Format-List
Get-ItemProperty -Path $RegUt | Select-Object ProxyEnable, ProxyServer, ProxyOverride | Format-List
netsh winhttp show proxy
Get-NetFirewallProfile -Profile Public | Select-Object Name, Enabled, DefaultInboundAction | Format-List
Get-Item $Kimenet | Select-Object FullName, Length, LastWriteTime | Format-List
