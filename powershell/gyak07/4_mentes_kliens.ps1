# 4_mentes_kliens.ps1 - mentés (szerver) és kliens beállítás

# ===== SZERVER: mentési meghajtó (E:) és Windows Server Backup =====
$Forras = 'C:\VallalatiAdatok'
$Cel    = 'E:'

# Az új, üres lemezből E: meghajtó (ha már van mentési meghajtó, ez a sor kimarad)
Get-Disk | Where-Object PartitionStyle -eq 'RAW' | Initialize-Disk -PartitionStyle GPT -PassThru |
    New-Partition -DriveLetter E -UseMaximumSize | Format-Volume -FileSystem NTFS -NewFileSystemLabel 'Mentes' -Confirm:$false

Install-WindowsFeature -Name Windows-Server-Backup -IncludeManagementTools
$Policy = New-WBPolicy
Add-WBFileSpec -Policy $Policy -FileSpec (New-WBFileSpec -FileSpec $Forras)
Add-WBBackupTarget -Policy $Policy -Target (New-WBBackupTarget -VolumePath $Cel)
Start-WBBackup -Policy $Policy

# ===== KLIENS - 1. rész: IP, DNS, átnevezés =====
$IP     = '192.168.50.10'
$Prefix = 24
$Atjaro = '192.168.50.254'
$DNS    = '192.168.50.1'
$Nev    = 'KLIENS-PU01'

$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix -DefaultGateway $Atjaro
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses $DNS
Rename-Computer -NewName $Nev -Force -Restart

# ===== KLIENS - 2. rész: belépés a tartományba (a tartományi rendszergazda adataival, nem kérdez) =====
$Domain      = 'cegem.local'
$Admin       = 'CEGEM\Administrator'
$AdminJelszo = 'Password123'                   # a tartományi rendszergazda jelszava
$cred = New-Object System.Management.Automation.PSCredential($Admin, (ConvertTo-SecureString $AdminJelszo -AsPlainText -Force))
Add-Computer -DomainName $Domain -Credential $cred -Force -Restart

# ===== KLIENS - 3. rész: P: meghajtó (tartományi felhasználóként, SIMA PowerShellben) =====
New-PSDrive -Name 'P' -PSProvider FileSystem -Root '\\dc-ceg-01\Penzugy$' -Persist
