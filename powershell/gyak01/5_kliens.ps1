# 5_kliens.ps1 - kliens: IP, privát hálózat, Foni meghajtói (K: Kozos, I: Informaciok, tartósan)
# Két rész: az 1. rendszergazdai, a 2. SIMA (nem rendszergazdai) PowerShellben!

# ===== 1. rész: IP, privát hálózat (Terminal (Admin)) =====
$IP     = '192.168.10.10'
$Prefix = 24

Set-TimeZone -Id 'Central Europe Standard Time'
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix
Set-NetConnectionProfile -InterfaceAlias $Adapter -NetworkCategory Private
Test-NetConnection -ComputerName 192.168.10.1 -Port 445 | Select-Object ComputerName, TcpTestSucceeded | Format-List

# ===== 2. rész: Foni meghajtói (SIMA PowerShell - különben a Fájlkezelő nem látja) =====
$Szerver = '192.168.10.1'
$Felh    = 'SZERVER\Foni'
$Jelszo  = 'Password123'

# A jelszó elmentése, hogy a tartós meghajtók újraindítás után is kapcsolódjanak
cmdkey /add:$Szerver /user:$Felh /pass:$Jelszo
New-SmbMapping -LocalPath 'K:' -RemotePath "\\$Szerver\Kozos"       -Persistent $true
New-SmbMapping -LocalPath 'I:' -RemotePath "\\$Szerver\Informaciok" -Persistent $true

# Ellenőrzés: Foni mindkettőbe írhat
Get-SmbMapping | Select-Object LocalPath, RemotePath, Status | Format-List
Set-Content -Path 'K:\proba_foni.txt' -Value 'Foni ir'
Set-Content -Path 'I:\proba_foni.txt' -Value 'Foni ir'
Get-ChildItem K:\, I:\
