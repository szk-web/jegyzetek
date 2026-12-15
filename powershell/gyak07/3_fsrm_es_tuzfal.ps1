# 3_fsrm_es_tuzfal.ps1 - FSRM, rejtett megosztás, kvóta, fájlszűrés, tűzfal

# ===== VÁLTOZÓK =====
$Mappa    = 'C:\VallalatiAdatok\Penzugy'
$Megoszt  = 'Penzugy$'                         # a $ a végén = rejtett megosztás
$Csoport  = 'CEGEM\G_Penzugy'
$Kvota    = 500MB
$Tiltott  = '*.mp3', '*.mp4', '*.avi'
$Halozat  = '192.168.50.0/24'
# ====================

# FSRM szolgáltatás
Install-WindowsFeature -Name FS-Resource-Manager -IncludeManagementTools

# Rejtett megosztás: a csoport és a rendszergazdák teljes joggal
New-SmbShare -Name $Megoszt -Path $Mappa -FullAccess $Csoport, 'Administrators'
# NTFS-jog a csoportnak (hogy a mappában tényleg írni is tudjanak)
icacls $Mappa /grant "${Csoport}:(OI)(CI)M"

# Kemény (Hard) kvóta - a New-FsrmQuota alapból kemény
New-FsrmQuota -Path $Mappa -Size $Kvota

# Fájlszűrés: multimédia tiltása (aktív = tényleg tilt)
New-FsrmFileGroup -Name 'Multimedia' -IncludePattern $Tiltott
New-FsrmFileScreen -Path $Mappa -IncludeGroup 'Multimedia' -Active

# Tűzfal: ping (ICMPv4 echo = típus 8) csak a helyi alhálózatból
New-NetFirewallRule -DisplayName 'Ping csak a helyi halozatbol' -Direction Inbound -Protocol ICMPv4 -IcmpType 8 `
    -RemoteAddress $Halozat -Action Allow
