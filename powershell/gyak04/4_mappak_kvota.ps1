# 4_mappak_kvota.ps1 - E:\Biztosító home mappák (H:), 300 MB-os kvóta sablon, E:\Közös (K:)
# Ékezetek vannak benne: futtatás előtt BOM-os átmentés (Get-Content -Encoding UTF8 -Raw | Set-Content -Encoding UTF8)!

# ===== VÁLTOZÓK =====
$Szerver      = 'VIZSGA'
$NetBios      = 'MODULZARO'
$OUDN         = 'OU=Biztosító,DC=MODULZARO,DC=LOCAL'
$Gyoker       = 'E:\Biztosító'      # az OU-nak megfelelő mappa
$HomeMegoszt  = 'Homes'
$Kvota        = 'Biztosító'         # kvótasablon neve
$Meret        = 300MB
$Kozos        = 'E:\Közös'
$KozosMegoszt = 'Kozos'             # megosztás neve ékezet nélkül
$Betu         = 'K:'
$Cimke        = 'Közös'
$LogonScript  = 'biztosito_kozos.cmd'
# ====================

# Home mappák: gyökér (öröklés ki, csak rendszergazdák + SYSTEM), megosztás, dolgozónként saját mappa teljes joggal
New-Item -ItemType Directory -Path $Gyoker -Force
icacls $Gyoker /inheritance:r /grant "Administrators:(OI)(CI)F" "SYSTEM:(OI)(CI)F"
New-SmbShare -Name $HomeMegoszt -Path $Gyoker -FullAccess 'Everyone'

$Dolgozok = Get-ADUser -Filter * -SearchBase $OUDN
foreach ($u in $Dolgozok) {
    $Login = $u.SamAccountName
    New-Item -ItemType Directory -Path "$Gyoker\$Login" -Force
    icacls "$Gyoker\$Login" /grant "${NetBios}\${Login}:(OI)(CI)F"
    Set-ADUser -Identity $Login -HomeDirectory "\\$Szerver\$HomeMegoszt\$Login" -HomeDrive 'H:'
}

# Kvóta: 300 MB, HARD (alapértelmezés), sablonként mentve; automatikus kvóta minden home mappára
Install-WindowsFeature -Name FS-Resource-Manager -IncludeManagementTools
New-FsrmQuotaTemplate -Name $Kvota -Size $Meret
New-FsrmAutoQuota -Path $Gyoker -Template $Kvota

# Közös mappa: megosztás + bejelentkezési szkript (K: meghajtó, Közös címke)
New-Item -ItemType Directory -Path $Kozos -Force
New-SmbShare -Name $KozosMegoszt -Path $Kozos -FullAccess 'Everyone'
$Netlogon = (Get-SmbShare -Name NETLOGON).Path
$Sorok = @(
    "reg add `"HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\MountPoints2\##$Szerver#$KozosMegoszt`" /v _LabelFromReg /d `"$Cimke`" /f"
    "net use $Betu \\$Szerver\$KozosMegoszt /persistent:no"
)
Set-Content -Path "$Netlogon\$LogonScript" -Value $Sorok -Encoding Oem      # Oem: a cmd így olvassa jól az ékezetet
foreach ($u in $Dolgozok) {
    Set-ADUser -Identity $u.SamAccountName -ScriptPath $LogonScript
}

# Ellenőrzés
Get-ChildItem $Gyoker
Get-ADUser -Filter * -SearchBase $OUDN -Properties HomeDirectory, HomeDrive, ScriptPath |
    Select-Object SamAccountName, HomeDirectory, HomeDrive, ScriptPath | Format-List
Get-FsrmQuotaTemplate -Name $Kvota | Select-Object Name, Size, SoftLimit | Format-List
Get-FsrmQuota | Select-Object Path, Size, SoftLimit | Format-List
Get-Content "$Netlogon\$LogonScript"
