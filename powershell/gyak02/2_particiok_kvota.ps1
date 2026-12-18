# 2_particiok_kvota.ps1 - 20 GB-os lemez partíciói, I: kvóta, Megoszt + TanarIr megosztás (9-13. pont)

# ===== VÁLTOZÓK =====
$Meret        = 20GB                 # erről a méretről ismerjük fel az új lemezt
$Figyelmeztet = 7MB
$Korlat       = 10MB
$Felhasznalok = 'Diak1', 'Diak2', 'Tanar1', 'Tanar2', 'Konyvtaros'
# ====================

# 9) MBR lemez: 10 GB elsődleges (F:), 9 GB kiterjesztett, benne 3 / 2 / 1 GB logikai (G:, H:, I:)
$Lemez = (Get-Disk | Where-Object Size -eq $Meret).Number
Initialize-Disk -Number $Lemez -PartitionStyle MBR
New-Partition -DiskNumber $Lemez -Size 10GB -DriveLetter F
New-Partition -DiskNumber $Lemez -Size 9GB -MbrType Extended
New-Partition -DiskNumber $Lemez -Size 3GB -DriveLetter G
New-Partition -DiskNumber $Lemez -Size 2GB -DriveLetter H
New-Partition -DiskNumber $Lemez -Size 1GB -DriveLetter I
Format-Volume -DriveLetter F -FileSystem NTFS -NewFileSystemLabel 'Data'  -Confirm:$false
Format-Volume -DriveLetter G -FileSystem NTFS -NewFileSystemLabel 'Data3' -Confirm:$false
Format-Volume -DriveLetter H -FileSystem NTFS -NewFileSystemLabel 'Data2' -Confirm:$false
Format-Volume -DriveLetter I -FileSystem NTFS -NewFileSystemLabel 'Data1' -Confirm:$false

# 10) NTFS lemezkvóta az I:-n felhasználónként: 7 MB figyelmeztetés, 10 MB korlát, a korlát felett nem írhat
fsutil quota enforce I:
foreach ($f in $Felhasznalok) {
    fsutil quota modify I: $Figyelmeztet $Korlat $f
}

# Próbamappa a kvóta teszteléséhez (11. pont): ide mindenki írhat
New-Item -ItemType Directory -Path 'I:\Kvotateszt' -Force
icacls 'I:\Kvotateszt' /grant 'Users:(OI)(CI)M'

# 12-13) Megoszt mappa, megosztás csak a tanároknak írási joggal: TanarIr
New-Item -ItemType Directory -Path 'I:\Megoszt' -Force
icacls 'I:\Megoszt' /inheritance:r /grant 'Administrators:(OI)(CI)F' 'SYSTEM:(OI)(CI)F' 'Tanarok:(OI)(CI)M'
New-SmbShare -Name 'TanarIr' -Path 'I:\Megoszt' -ChangeAccess 'Tanarok'

# Ellenőrzés
Get-Partition -DiskNumber $Lemez | Select-Object PartitionNumber, DriveLetter, Size, Type | Format-Table
Get-Volume -DriveLetter F, G, H, I | Select-Object DriveLetter, FileSystemLabel, FileSystem, Size | Format-Table
fsutil quota query I:
Get-SmbShareAccess -Name 'TanarIr' | Format-List
