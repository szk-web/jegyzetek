# 1_szerver_alap.ps1 - DC-CEG-01 alapbeállításai

# ===== VÁLTOZÓK =====
$Nev    = 'DC-CEG-01'
$IP     = '192.168.50.1'
$Prefix = 24                                   # 255.255.255.0
$Atjaro = '192.168.50.254'
$DNS    = '127.0.0.1'
$Mappak = 'C:\VallalatiAdatok\Penzugy', 'C:\VallalatiAdatok\Logisztika', 'C:\VallalatiAdatok\Kozos'
# ====================

# Hálókártya neve (az első, ami működik)
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name

# Statikus IP, átjáró, DNS
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix -DefaultGateway $Atjaro
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses $DNS

# IPv6 letiltása a kártyán
Disable-NetAdapterBinding -Name $Adapter -ComponentID ms_tcpip6

# Mappák
New-Item -ItemType Directory -Path $Mappak -Force

# Időzóna (a gyári csendes-óceáni idő helyett magyar idő)
Set-TimeZone -Id 'Central Europe Standard Time'
Get-Date

# Átnevezés és újraindítás
Rename-Computer -NewName $Nev -Force -Restart
