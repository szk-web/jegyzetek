# 4_tavoli_kezeles.ps1 - ADMIN-PC: IP, név, tartomány, távoli lekérdezés a DC-CORE-01-ről
# Három rész: az 1. és a 2. rész végén a kliens újraindul.

# ===== 1. rész: IP, DNS, név =====
$IP     = '10.10.10.10'
$Prefix = 24
$Atjaro = '10.10.10.254'
$DNS    = '10.10.10.1'
$Nev    = 'ADMIN-PC'

$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix -DefaultGateway $Atjaro
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses $DNS
Rename-Computer -NewName $Nev -Force -Restart

# ===== 2. rész: belépés a tartományba (kérdezés nélkül) =====
$Domain      = 'iroda.local'
$Admin       = 'IRODA\Administrator'
$AdminJelszo = 'Password123'
$cred = New-Object System.Management.Automation.PSCredential($Admin, (ConvertTo-SecureString $AdminJelszo -AsPlainText -Force))
Add-Computer -DomainName $Domain -Credential $cred -Force -Restart

# ===== 3. rész: távoli lekérdezés a szerverről (IRODA\Administrator-ként belépve) =====
$Szerver = 'DC-CORE-01'
Invoke-Command -ComputerName $Szerver -ScriptBlock {
    Get-PSDrive C | Select-Object Name, @{n='SzabadGB'; e={[math]::Round($_.Free / 1GB, 2)}}
    Get-EventLog -LogName System -Newest 10 | Select-Object TimeGenerated, EntryType, Source, Message
}
