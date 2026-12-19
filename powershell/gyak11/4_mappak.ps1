# 4_mappak.ps1 - mappák, NTFS-jogok, megosztások, FSRM kvóta és fájlszűrés (10-12. pont)

# ===== VÁLTOZÓK =====
$Gyoker = 'C:\Zoldkert'
$Alap   = 'Administrators:(OI)(CI)F', 'SYSTEM:(OI)(CI)F'
$Mappak = @(
    @{ Nev = 'Iroda';  Jogok = 'G_Iroda:(OI)(CI)M' }
    @{ Nev = 'Raktar'; Jogok = 'G_Raktar:(OI)(CI)M', 'G_Iroda:(OI)(CI)RX' }
    @{ Nev = 'Kozos';  Jogok = 'Domain Users:(OI)(CI)M' }
)
$MegosztJog = 'Everyone'
$Mappa      = 'C:\Zoldkert\Raktar'              # kvóta
$Kvota      = 200MB
$SzuroMappa = 'C:\Zoldkert\Kozos'               # fájlszűrés
$Tiltott    = '*.mp3', '*.mp4'
# ====================

# 10-11) Mappák, jogok, megosztások
foreach ($m in $Mappak) {
    $Ut = "$Gyoker\$($m.Nev)"
    New-Item -ItemType Directory -Path $Ut -Force
    icacls $Ut /inheritance:r /grant $Alap $m.Jogok
    New-SmbShare -Name $m.Nev -Path $Ut -FullAccess $MegosztJog
}

# 12) FSRM: kemény kvóta + fájlszűrés
New-FsrmQuota -Path $Mappa -Size $Kvota
New-FsrmFileGroup -Name 'Tiltott fajlok' -IncludePattern $Tiltott
New-FsrmFileScreen -Path $SzuroMappa -IncludeGroup 'Tiltott fajlok' -Active

# Ellenőrzés
foreach ($m in $Mappak) { icacls "$Gyoker\$($m.Nev)" }
Get-SmbShare | Where-Object Path -like "$Gyoker*" | Select-Object Name, Path
Get-FsrmQuota | Select-Object Path, Size, SoftLimit
Get-FsrmFileScreen | Select-Object Path, IncludeGroup, Active
