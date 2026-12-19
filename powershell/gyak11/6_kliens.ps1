# 6_kliens.ps1 - kliens: név, DHCP | tartomány | K: meghajtó feher.lilla-ként (16-17. pont)

# ===== 1. rész: DHCP, gépnév (Terminal Admin) =====
$GepNev = 'ZK-PC01'
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
Set-NetIPInterface -InterfaceAlias $Adapter -Dhcp Enabled                     # címet DHCP-ről kap
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ResetServerAddresses     # DNS is DHCP-ről
ipconfig /renew
Rename-Computer -NewName $GepNev -Force -Restart

# ===== 2. rész: tartományba léptetés (Terminal Admin) =====
$Domain      = 'zoldkert.local'
$Admin       = 'ZOLDKERT\Administrator'
$AdminJelszo = 'Password123'                    # a tartományi rendszergazda jelszava
ipconfig | Select-String 'IPv4'                 # 172.16.5.120 (foglalás)
Resolve-DnsName $Domain                         # 172.16.5.10
$cred = New-Object System.Management.Automation.PSCredential($Admin, (ConvertTo-SecureString $AdminJelszo -AsPlainText -Force))
Add-Computer -DomainName $Domain -Credential $cred -Force -Restart

# ===== 3. rész: K: meghajtó - feher.lilla-ként belépve, SIMA PowerShell =====
$Betu = 'K'
$Ut   = '\\ZK-DC01\Kozos'
New-PSDrive -Name $Betu -PSProvider FileSystem -Root $Ut -Persist
Get-PSDrive $Betu
