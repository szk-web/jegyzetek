# 4_mappak_kvota.ps1 - E:\Biztosító\<osztály>\<dolgozó> home mappák (H:), Sales kvóta 150 MB, E:\Közös (K:)
# Ékezetek vannak benne: futtatás előtt BOM-os átmentés (Get-Content -Encoding UTF8 -Raw | Set-Content -Encoding UTF8)!

# ===== VÁLTOZÓK =====
$Szerver      = 'VIZSGA2'
$NetBios      = 'VIZSGA'
$DN           = 'DC=VIZSGA,DC=LOCAL'
$FoOU         = 'Biztosító'
$Osztalyok    = 'Sales', 'Marketing', 'HR'
$Gyoker       = 'E:\Biztosító'      # a feladatban "K:" elírás - a lemez az E:
$HomeMegoszt  = 'Homes'
$KvotaMappa   = 'E:\Biztosító\Sales'
$Kvota        = 'Biztosító'         # kvótasablon neve
$Meret        = 150MB
$Kozos        = 'E:\Közös'
$KozosMegoszt = 'Kozos'
$Betu         = 'K:'
$Cimke        = 'Közös'
$LogonScript  = 'biztosito_kozos.cmd'
# ====================

# Mappaszerkezet az OU-k szerint: gyökér (csak rendszergazdák + SYSTEM), megosztás, osztálymappák
New-Item -ItemType Directory -Path $Gyoker -Force
icacls $Gyoker /inheritance:r /grant "Administrators:(OI)(CI)F" "SYSTEM:(OI)(CI)F"
New-SmbShare -Name $HomeMegoszt -Path $Gyoker -FullAccess 'Everyone'

foreach ($o in $Osztalyok) {
    New-Item -ItemType Directory -Path "$Gyoker\$o" -Force
    # Az osztály dolgozói: saját home mappa teljes joggal, H: meghajtó
    foreach ($u in (Get-ADUser -Filter * -SearchBase "OU=$o,OU=$FoOU,$DN")) {
        $Login = $u.SamAccountName
        New-Item -ItemType Directory -Path "$Gyoker\$o\$Login" -Force
        icacls "$Gyoker\$o\$Login" /grant "${NetBios}\${Login}:(OI)(CI)F"
        Set-ADUser -Identity $Login -HomeDirectory "\\$Szerver\$HomeMegoszt\$o\$Login" -HomeDrive 'H:'
    }
}

# Kvóta: a Sales home mappái 150 MB, HARD (alapértelmezés), sablonként mentve
Install-WindowsFeature -Name FS-Resource-Manager -IncludeManagementTools
New-FsrmQuotaTemplate -Name $Kvota -Size $Meret
New-FsrmAutoQuota -Path $KvotaMappa -Template $Kvota

# Közös mappa: megosztás + bejelentkezési szkript minden dolgozónak (K: meghajtó, Közös címke)
New-Item -ItemType Directory -Path $Kozos -Force
New-SmbShare -Name $KozosMegoszt -Path $Kozos -FullAccess 'Everyone'
$Netlogon = (Get-SmbShare -Name NETLOGON).Path
$Sorok = @(
    "reg add `"HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\MountPoints2\##$Szerver#$KozosMegoszt`" /v _LabelFromReg /d `"$Cimke`" /f"
    "net use $Betu \\$Szerver\$KozosMegoszt /persistent:no"
)
Set-Content -Path "$Netlogon\$LogonScript" -Value $Sorok -Encoding Oem
foreach ($u in (Get-ADUser -Filter * -SearchBase "OU=$FoOU,$DN")) {
    Set-ADUser -Identity $u.SamAccountName -ScriptPath $LogonScript
}

# Ellenőrzés
Get-ChildItem $Gyoker -Recurse -Directory | Select-Object FullName | Format-List
Get-ADUser -Filter * -SearchBase "OU=$FoOU,$DN" -Properties HomeDirectory, HomeDrive, ScriptPath |
    Select-Object SamAccountName, HomeDirectory, HomeDrive, ScriptPath | Format-List
Get-FsrmQuota | Select-Object Path, Size, SoftLimit | Format-List
