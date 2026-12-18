# 1_alap.ps1 - szerver: IP, privát hálózat, fájlmegosztás a tűzfalon, név (munkacsoport, nincs tartomány)
# A végén a szerver újraindul.

# ===== VÁLTOZÓK =====
$Nev    = 'SZERVER'
$IP     = '192.168.10.1'
$Prefix = 24
# ====================

Set-TimeZone -Id 'Central Europe Standard Time'
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength $Prefix

# Privát hálózat + fájl- és nyomtatómegosztás engedélyezése a tűzfalon (a kliens elérje a megosztásokat)
Set-NetConnectionProfile -InterfaceAlias $Adapter -NetworkCategory Private
Enable-NetFirewallRule -DisplayGroup 'File and Printer Sharing'

Rename-Computer -NewName $Nev -Force -Restart
