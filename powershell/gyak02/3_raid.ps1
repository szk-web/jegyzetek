# 3_raid.ps1 - RAID0 / RAID1 / RAID5 a 3 db 10 GB-os lemezen (Storage Spaces) (15-18. pont)
# Egyszerre egy RAID-et készítünk: a $Tipus átírásával háromszor futtatjuk, közben a gazdagépen kivesszük egy lemezt.

# ===== VÁLTOZÓK =====
$Tipus = 'Simple'                    # Simple = RAID0, Mirror = RAID1, Parity = RAID5
$Nev   = 'RAID0'                     # RAID0 / RAID1 / RAID5 (a kötet címkéje is)
$Betu  = 'R'
$Meret = 10GB
# ====================

# Tároló készlet (pool) a három üres 10 GB-os lemezből, rajta a virtuális lemez a kért RAID-típussal
$Lemezek = Get-PhysicalDisk -CanPool $true | Where-Object Size -eq $Meret
New-StoragePool -FriendlyName 'RAIDPool' -StorageSubsystemFriendlyName 'Windows Storage*' -PhysicalDisks $Lemezek
New-VirtualDisk -StoragePoolFriendlyName 'RAIDPool' -FriendlyName $Nev -ResiliencySettingName $Tipus -UseMaximumSize -ProvisioningType Fixed

# Egyetlen maximális méretű partíció
Get-VirtualDisk -FriendlyName $Nev | Get-Disk | Initialize-Disk -PartitionStyle GPT -PassThru |
    New-Partition -DriveLetter $Betu -UseMaximumSize | Format-Volume -FileSystem NTFS -NewFileSystemLabel $Nev -Confirm:$false

# Mappák és fájlok a próbához
New-Item -ItemType Directory -Path "${Betu}:\Proba" -Force
Set-Content -Path "${Betu}:\Proba\szoveg.txt" -Value "$Nev proba $(Get-Date)"
fsutil file createnew "${Betu}:\Proba\nagy.bin" 100000000

# Rögzítsd: a partíció mérete
Get-Volume -DriveLetter $Betu | Select-Object DriveLetter, FileSystemLabel, @{n='MeretGB'; e={[math]::Round($_.Size / 1GB, 2)}} | Format-List
Get-ChildItem "${Betu}:\Proba"
